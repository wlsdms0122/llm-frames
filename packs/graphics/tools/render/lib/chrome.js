import { spawn } from "node:child_process";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Stop } from "./stop.js";

// sRGB keeps colours the same on every display, and the throttling flags keep a page that is never shown at full
// speed. Raster on the CPU, done whole, draws a page's text and edges the same whatever it drew before; WebGL stays on
// the GPU.
const FLAGS = [
  "--headless=new",
  "--remote-debugging-port=0",
  "--hide-scrollbars",
  "--mute-audio",
  "--force-color-profile=srgb",
  "--autoplay-policy=no-user-gesture-required",
  "--disable-background-timer-throttling",
  "--disable-renderer-backgrounding",
  "--disable-backgrounding-occluded-windows",
  "--ignore-gpu-blocklist",
  "--disable-gpu-rasterization",
  "--disable-partial-raster",
  "--no-first-run",
  "--no-default-browser-check",
];

export async function launch(executable) {
  const profile = await mkdtemp(join(tmpdir(), "graphics-render-"));
  const child = spawn(executable, [...FLAGS, `--user-data-dir=${profile}`, "about:blank"], {
    stdio: ["ignore", "ignore", "pipe"],
  });
  let output = "";
  const endpoint = await new Promise((resolve, reject) => {
    child.stderr.on("data", (chunk) => {
      output = (output + chunk).slice(-4000);
      const match = output.match(/DevTools listening on (ws:\/\/\S+)/);
      if (match) resolve(match[1]);
    });
    child.on("error", (error) => reject(new Stop(`cannot start Chrome at ${executable}: ${error.message}`)));
    child.on("exit", (code) => reject(new Stop(`Chrome exited with ${code} before it took a connection: ${output.trim()}`)));
  });
  const socket = new WebSocket(endpoint);
  await new Promise((resolve, reject) => {
    socket.onopen = resolve;
    socket.onerror = () => reject(new Stop(`cannot connect to Chrome at ${endpoint}`));
  });
  return new Browser(child, socket, profile);
}

class Browser {
  constructor(child, socket, profile) {
    this.child = child;
    this.socket = socket;
    this.profile = profile;
    this.next = 1;
    this.pending = new Map();
    this.pages = new Map();
    this.exited =
      child.exitCode !== null || child.signalCode !== null ? Promise.resolve() : new Promise((resolve) => child.once("exit", resolve));
    socket.onmessage = (event) => this.receive(JSON.parse(event.data));
    socket.onclose = () => this.lost();
    this.exited.then(() => this.lost());
  }

  // Every call still waiting stops, as no answer comes once Chrome or its connection is gone.
  lost() {
    this.gone = true;
    for (const call of this.pending.values()) call.reject(new Stop(`Chrome closed while it was asked ${call.method}`));
    this.pending.clear();
    for (const page of this.pages.values()) page.loading?.reject(new Stop("Chrome closed while a page was loading"));
  }

  // The calls still waiting on the page of `sessionId` stop with `error`, as its renderer will not answer them.
  crashed(sessionId, error) {
    for (const [id, call] of this.pending) {
      if (call.sessionId !== sessionId) continue;
      this.pending.delete(id);
      call.reject(error);
    }
  }

  receive(message) {
    if (message.id !== undefined) {
      const call = this.pending.get(message.id);
      this.pending.delete(message.id);
      if (message.error) call.reject(new Error(`${call.method}: ${message.error.message}`));
      else call.resolve(message.result);
      return;
    }
    this.pages.get(message.sessionId)?.event(message.method, message.params);
  }

  send(method, params = {}, sessionId = undefined) {
    if (this.gone) return Promise.reject(new Stop(`Chrome closed before it was asked ${method}`));
    const id = this.next++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject, method, sessionId });
      this.socket.send(JSON.stringify({ id, method, params, sessionId }));
    });
  }

  // A window of `width` x `height` CSS pixels drawn at `scale` device pixels each, with a transparent background.
  // Each page has a window of its own, since a tab behind another is not always drawn when it is captured.
  async page(width, height, scale) {
    const { targetId } = await this.send("Target.createTarget", { url: "about:blank", newWindow: true });
    const { sessionId } = await this.send("Target.attachToTarget", { targetId, flatten: true });
    const page = new Page(this, targetId, sessionId);
    this.pages.set(sessionId, page);
    await page.send("Page.enable");
    await page.send("Runtime.enable");
    await page.send("Inspector.enable");
    await page.send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: scale, mobile: false });
    await page.send("Emulation.setDefaultBackgroundColorOverride", { color: { r: 0, g: 0, b: 0, a: 0 } });
    return page;
  }

  // Chrome writes its profile until it exits, so the profile is removed after that.
  async close() {
    const later = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
    this.send("Browser.close").catch(() => {});
    if ((await Promise.race([this.exited.then(() => true), later(3000)])) !== true) {
      this.child.kill("SIGKILL");
      await this.exited;
    }
    this.socket.close();
    await rm(this.profile, { recursive: true, force: true, maxRetries: 3 }).catch(() => {});
  }
}

class Page {
  constructor(browser, targetId, sessionId) {
    this.browser = browser;
    this.targetId = targetId;
    this.sessionId = sessionId;
    this.errors = [];
    this.loading = null;
  }

  send(method, params) {
    return this.browser.send(method, params, this.sessionId);
  }

  event(method, params) {
    if (method === "Page.loadEventFired") this.loading?.resolve();
    if (method === "Inspector.targetCrashed") {
      const error = new Error("the page's renderer crashed");
      this.loading?.reject(error);
      this.browser.crashed(this.sessionId, error);
    }
    if (method === "Runtime.exceptionThrown") {
      this.errors.push(params.exceptionDetails.exception?.description ?? params.exceptionDetails.text);
    }
    if (method === "Runtime.consoleAPICalled" && params.type === "error") {
      this.errors.push(params.args.map((arg) => arg.value ?? arg.description).join(" "));
    }
  }

  async open(url) {
    const loaded = new Promise((resolve, reject) => {
      this.loading = { resolve, reject };
    });
    await Promise.all([this.send("Page.navigate", { url }), loaded]);
  }

  async evaluate(expression) {
    const result = await this.send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
    if (result.exceptionDetails) {
      const details = result.exceptionDetails;
      throw new Error(details.exception?.value ?? details.exception?.description ?? details.text);
    }
    return result.result.value;
  }

  async screenshot() {
    const { data } = await this.send("Page.captureScreenshot", {
      format: "png",
      fromSurface: true,
      optimizeForSpeed: true,
    });
    return data;
  }

  async close() {
    this.browser.pages.delete(this.sessionId);
    await this.browser.send("Target.closeTarget", { targetId: this.targetId });
  }
}
