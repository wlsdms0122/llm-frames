import { createHash } from "node:crypto";
import { mkdir, readFile, readdir, rename, rm, stat, writeFile } from "node:fs/promises";
import { registerHooks } from "node:module";
import { dirname, join, relative } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { sampleTimes } from "../page/common/sampling.js";
import { CACHE, partialDirectory, sequenceDirectory, used } from "./cache.js";
import { launch } from "./chrome.js";
import { FaceFiles, stretch } from "./fonts.js";
import { sequenceFacts } from "./frames.js";
import { TOOL, collect, completed, plan, sceneNames } from "./requests.js";
import { serve } from "./server.js";
import { Stop, quoted } from "./stop.js";

const HERE = dirname(dirname(fileURLToPath(import.meta.url)));
const PAGE = join(HERE, "page");
const SCENES = join(PAGE, "scenes");
const COMMON = join(PAGE, "common");
const HELPERS = "graphics/";
const VENDOR = join(HERE, "vendor");
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const PAGES = 4;
const FRAMES_PER_PAGE = 20;
// The options of frames written before a tool's name, which frames passes on to the tool and the tool to each frames
// command it runs.
const GLOBAL_OPTIONS = ["--theme", "--decoder", "--renderer", "--mixer", "--encoder", "--shaper", "--memory"];

// A scene module imports the shared helpers as `graphics/<file>`, here as in the page's import map.
registerHooks({
  resolve(specifier, context, nextResolve) {
    if (!specifier.startsWith(HELPERS)) return nextResolve(specifier, context);
    return { url: pathToFileURL(join(COMMON, specifier.slice(HELPERS.length))).href, shortCircuit: true };
  },
});

const usage = (scenes) => `frames ${TOOL} [--cache <dir>] [--chrome <path>] [--pages <n>] [--args <args.json>] <document.json | ->

Prints the document with every request for ${TOOL}, standing where media does, replaced by the image sequence
it draws:

  "media": {"tool": "${TOOL}", "scene": "counter", "duration": 3, "args": {"to": 12840}}

  scene       the scene to draw: ${scenes.join(", ")}
              or the absolute path of a scene module, a .js file (README.md)
  duration    the seconds the scene lasts, above 0. Default: the end of the media range its clip plays, where
              that range does not run to the media's own end
  size        the picture's [width, height] in pixels. Default: the format size of the sequence the request is in
  fps         the frames a second it is drawn at. Default: the format fps of the sequence the request is in
  args        the scene's arguments, each with its default (README.md)
  quality     {supersample, blur, shutter, draft}. Default: the scene's

Colour arguments take the name of a colour of the theme the request's sequence resolves with, or CSS, and a scene
that takes "font" is given the theme's font where args give none. A request for any other tool is left as written.
The theme, the faces of the pack fonts its font is set in, which the page loads, and the clip's range are asked of the
frames in FRAMES_EXECUTABLE, with the global options written before the tool's name and --args.

  <document.json | ->  The document, as an absolute path, or - for standard input.
  --cache <dir>        Where drawn sequences are kept and found again. Default: ~/Library/Caches/frames-graphics
  --chrome <path>      The Chrome executable that draws. Default: ${CHROME}
  --pages <n>          The pages that draw one request at once, each over its own run of frames. Default: ${PAGES}
  --args <args.json>   The arguments of a template document, as an absolute path, which frames reads its theme and
                       its clips' ranges with.
  --help               Prints this help.`;

function parse(argv) {
  const options = { cache: CACHE, chrome: CHROME, pages: PAGES, document: null, args: null, globals: [] };
  for (let index = 0; index < argv.length; index++) {
    const argument = argv[index];
    if (argument === "--help" || argument === "-h") return null;
    if (GLOBAL_OPTIONS.includes(argument)) {
      const value = argv[++index];
      if (value === undefined) throw new Stop(`${argument} needs a value`);
      options.globals.push(argument, value);
    } else if (["--cache", "--chrome", "--pages", "--args"].includes(argument)) {
      const value = argv[++index];
      if (value === undefined) throw new Stop(`${argument} needs a value`);
      if (argument === "--pages") {
        if (!/^[1-9][0-9]*$/.test(value)) throw new Stop(`--pages: expected a whole number above 0, found ${quoted(value)}`);
        options.pages = Number(value);
      } else {
        if (!value.startsWith("/")) throw new Stop(`${argument} ${quoted(value)} is not an absolute path, and paths are absolute`);
        options[argument.slice(2)] = value;
      }
    } else if (argument.startsWith("--")) {
      throw new Stop(`unknown option ${argument}`);
    } else if (options.document !== null) {
      throw new Stop(`one document is taken, and ${argument} is a second`);
    } else {
      options.document = argument;
    }
  }
  if (options.document === null) throw new Stop("a document is needed, as an absolute path or -");
  if (options.document !== "-" && !options.document.startsWith("/")) {
    throw new Stop(`<document.json> ${quoted(options.document)} is not an absolute path, and paths are absolute`);
  }
  return options;
}

async function load(document) {
  let text;
  try {
    text = document === "-" ? await readStream(process.stdin) : await readFile(document, "utf8");
  } catch (error) {
    throw new Stop(`cannot read ${document}: ${error.message}`);
  }
  if (document === "-" && !text.trim()) throw new Stop("standard input is empty, so there is no document to read");
  let value;
  try {
    value = JSON.parse(text);
  } catch (error) {
    throw new Stop(`${document} is not JSON: ${error.message}`);
  }
  if (!value || typeof value !== "object" || value.kind !== "sequence") throw new Stop(`${document} is not a sequence document`);
  return value;
}

async function readStream(stream) {
  const chunks = [];
  for await (const chunk of stream) chunks.push(chunk);
  return Buffer.concat(chunks).toString("utf8");
}

// A hash of the code that draws: the tool's files and the versions of its libraries, so a change to either draws
// again.
async function codeHash() {
  const hash = createHash("sha256");
  const files = [join(HERE, "render"), join(VENDOR, "versions.json")];
  async function walk(directory) {
    for (const entry of (await readdir(directory, { withFileTypes: true })).sort((a, b) => (a.name < b.name ? -1 : 1))) {
      const path = join(directory, entry.name);
      if (entry.isDirectory()) await walk(path);
      else files.push(path);
    }
  }
  await walk(join(HERE, "lib"));
  await walk(PAGE);
  for (const file of files) {
    hash.update(relative(HERE, file));
    hash.update(await readFile(file).catch(() => Buffer.alloc(0)));
  }
  return hash.digest("hex");
}

// The faces the page loads, each served: `{family, url, weight, stretch, style, file, name}`. The report lists a
// family's faces in the order frames prefers among faces that match equally, and the page's font matching takes the
// face added last among them, so they are added in reverse report order.
async function pageFaces(plan, faces) {
  const served = [];
  for (const face of plan.faces) {
    const url = await faces.served(face).catch((error) => {
      throw error instanceof Stop ? new Stop(`${plan.where}: the theme's font: ${error.message}`) : error;
    });
    const { family, weight, width, style, file, name } = face;
    served.push({ family, url, weight, stretch: stretch(width), style, file, name });
  }
  return served.reverse();
}

function html(plan, faces) {
  const config = {
    scene: plan.scene,
    sceneUrl: plan.sceneUrl,
    width: plan.width,
    height: plan.height,
    fps: plan.fps,
    frames: plan.frames,
    duration: plan.duration,
    supersample: plan.supersample,
    encoding: plan.encoding,
    args: plan.args,
    colors: plan.colors,
    faces,
  };
  const imports = {
    three: "/v/three/build/three.module.js",
    "three/addons/": "/v/three/examples/jsm/",
    [HELPERS]: "/p/common/",
  };
  return `<!doctype html>
<html><head><meta charset="utf-8">
<style>html, body { margin: 0; background: transparent; overflow: hidden; } #root { position: relative; overflow: hidden; }</style>
<script>window.__config = ${JSON.stringify(config).replace(/</g, "\\u003c")};</script>
<script src="/p/clock.js"></script>
<script type="importmap">${JSON.stringify({ imports })}</script>
<script type="module" src="/p/host.js"></script>
</head><body><div id="root"></div></body></html>`;
}

function ranges(frames, pages) {
  const count = Math.max(1, Math.min(pages, Math.ceil(frames / FRAMES_PER_PAGE)));
  return Array.from({ length: count }, (_, index) => [
    Math.round((frames * index) / count),
    Math.round((frames * (index + 1)) / count),
  ]);
}

function failure(plan, page, server, error) {
  const notes = [...page.errors];
  if (server.missing.size) notes.push(`not found: ${[...server.missing].join(", ")}`);
  return new Stop(`${plan.where}: the scene ${quoted(plan.scene)} failed: ${error.message}${notes.length ? ` (${notes.join("; ")})` : ""}`);
}

// `promise`, a page expression, failing with the reason alone rather than the stack it was thrown with.
function reason(promise) {
  return `${promise}.catch((error) => { throw error?.message ?? String(error); })`;
}

async function drawRange(plan, [first, end], context, url, directory) {
  const page = await context.browser.page(plan.width, plan.height, plan.kind === "dom" ? plan.supersample : 1);
  try {
    await page.open(url).catch((error) => {
      throw failure(plan, page, context.server, error);
    });
    await page.evaluate(reason("window.__ready")).catch((error) => {
      throw failure(plan, page, context.server, error);
    });
    for (let frame = first; frame < end; frame++) {
      const times = sampleTimes(frame, plan.fps, plan.blur, plan.shutter);
      let data;
      try {
        if (plan.kind === "canvas") {
          data = await page.evaluate(reason(`window.__frame(${frame}, ${JSON.stringify(times)})`));
        } else {
          const shots = [];
          for (const time of times) {
            await page.evaluate(reason(`window.__seek(${time}, ${frame})`));
            shots.push(await page.screenshot());
          }
          data = shots.length === 1 && plan.supersample === 1 ? shots[0] : await page.evaluate(reason(`window.__average(${JSON.stringify(shots)})`));
        }
      } catch (error) {
        throw error instanceof Stop ? error : failure(plan, page, context.server, new Error(`at frame ${frame}: ${error.message}`));
      }
      const name = `${String(frame).padStart(5, "0")}.${plan.encoding === "jpeg" ? "jpg" : "png"}`;
      await writeFile(join(directory, name), Buffer.from(data, "base64"));
    }
  } finally {
    await page.close().catch(() => {});
  }
}

async function exists(path) {
  return (await stat(path).catch(() => null)) !== null;
}

// The directory that holds the request's frames, drawn unless the cache already holds them, its last use set to now.
async function draw(plan, context, options) {
  const directory = sequenceDirectory(options.cache, plan.key);
  if (await exists(directory)) {
    await used(directory);
    process.stderr.write(`${TOOL}: ${plan.where}: ${plan.scene}, ${plan.frames} frames found in ${directory}\n`);
    return directory;
  }
  const started = performance.now();
  context.server.missing.clear();
  context.browser ??= await launch(options.chrome);
  const partial = partialDirectory(options.cache, plan.key, process.pid);
  await rm(partial, { recursive: true, force: true });
  await mkdir(partial, { recursive: true });
  try {
    const url = context.server.add(plan.key, html(plan, await pageFaces(plan, context.faces)));
    await Promise.all(ranges(plan.frames, options.pages).map((range) => drawRange(plan, range, context, url, partial)));
    await rename(partial, directory).catch(async (error) => {
      if (!(await exists(directory))) throw error;
    });
  } finally {
    await rm(partial, { recursive: true, force: true });
  }
  await used(directory);
  const seconds = ((performance.now() - started) / 1000).toFixed(1);
  process.stderr.write(`${TOOL}: ${plan.where}: ${plan.scene}, ${plan.frames} frames drawn in ${seconds} s into ${directory}\n`);
  return directory;
}

export async function main(argv) {
  let context = null;
  try {
    const options = parse(argv);
    if (options === null) {
      process.stdout.write(`${usage(await sceneNames(SCENES))}\n`);
      return 0;
    }
    const document = await load(options.document);
    const found = collect(document);
    if (found.length) {
      const code = await codeHash();
      const mounts = [];
      const checked = [];
      for (const request of found) checked.push(await plan(request, { scenes: SCENES, mounts }));
      const facts = await sequenceFacts(document, found, checked, options.globals, options.args);
      const plans = checked.map((each, index) => completed(each, facts[index], code));
      context = { browser: null, server: await serve({ page: PAGE, vendor: VENDOR, mounts }), faces: new FaceFiles(mounts) };
      for (const [index, each] of plans.entries()) {
        const directory = await draw(each, context, options);
        found[index].holder[found[index].key] = { kind: "imageSequence", directory, fps: each.fps };
      }
    }
    process.stdout.write(`${JSON.stringify(document, null, 2)}\n`);
    return 0;
  } catch (error) {
    process.stderr.write(`${TOOL}: ${error instanceof Stop ? error.message : error.stack}\n`);
    return 1;
  } finally {
    await context?.browser?.close();
    await context?.server.close();
    await context?.faces.close();
  }
}
