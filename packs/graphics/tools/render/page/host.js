import { Accumulator } from "./accumulator.js";

// Classic-script libraries: the file under /v/ and the global it defines.
const LIBRARIES = {
  d3: ["d3/d3.min.js", "d3"],
  matter: ["matter-js/matter.min.js", "Matter"],
  lottie: ["lottie-web/lottie_canvas.min.js", "lottie"],
};

const config = window.__config;
const root = document.getElementById("root");
const loaded = new Map();
let accumulator = null;
let draw = null;
let canvas = null;

function script(url) {
  return new Promise((resolve, reject) => {
    const element = document.createElement("script");
    element.src = url;
    element.onload = resolve;
    element.onerror = () => reject(new Error(`cannot load the script ${url}`));
    document.head.appendChild(element);
  });
}

async function lib(name) {
  if (!(name in LIBRARIES)) throw new Error(`no library is named ${name}`);
  if (!loaded.has(name)) {
    const [file, global] = LIBRARIES[name];
    loaded.set(name, script(`/v/${file}`).then(() => window[global]));
  }
  return loaded.get(name);
}

async function image(url) {
  const element = new Image();
  element.src = url;
  await element.decode().catch(() => {
    throw new Error(`cannot decode the image ${url}`);
  });
  return element;
}

async function video(url) {
  const element = document.createElement("video");
  element.muted = true;
  element.preload = "auto";
  element.playsInline = true;
  element.src = url;
  await new Promise((resolve, reject) => {
    element.onloadeddata = resolve;
    element.onerror = () => reject(new Error(`cannot load the video ${url}`));
  });
  return element;
}

// Moves `element` to `time` seconds, held 1 ms before its end, and waits until the frame there is shown. A seek that
// fails or is not done in 10 s stops the frame rather than draw the frame shown before it.
async function seek(element, time) {
  const target = Math.max(0, Math.min(time, element.duration - 0.001));
  if (element.currentTime === target && element.readyState >= 2) return;
  await new Promise((resolve, reject) => {
    const finish = (error) => {
      clearTimeout(timer);
      element.removeEventListener("seeked", seeked);
      element.removeEventListener("error", failed);
      if (error) reject(error);
      else resolve();
    };
    const seeked = () => finish();
    const failed = () => finish(new Error(`cannot seek the video ${element.src} to ${target} s`));
    const timer = setTimeout(failed, 10000);
    element.addEventListener("seeked", seeked);
    element.addEventListener("error", failed);
    element.currentTime = target;
  });
}

// Adds each pack font face of the theme's font to the page's fonts, loaded.
async function loadFaces() {
  for (const face of config.faces) {
    const loaded = new FontFace(face.family, `url("${face.url}")`, { weight: String(face.weight), stretch: face.stretch, style: face.style });
    await loaded.load().catch((error) => {
      throw new Error(`cannot load the face ${face.name} of the theme's font "${face.family}" from ${face.file}: ${error.message}`);
    });
    document.fonts.add(loaded);
  }
}

async function icon(name) {
  const response = await fetch(`/v/lucide-static/icons/${encodeURIComponent(name)}.svg`);
  if (!response.ok) throw new Error(`no Lucide icon is named "${name}"`);
  return response.text();
}

function encode(picture) {
  const url = config.encoding === "jpeg" ? picture.toDataURL("image/jpeg", 0.95) : picture.toDataURL("image/png");
  return url.slice(url.indexOf(",") + 1);
}

function averager() {
  accumulator ??= new Accumulator(config.width, config.height, config.supersample);
  return accumulator;
}

async function drawAt(time, frame) {
  window.__clock.set(time * 1000);
  await draw(time, frame);
}

// A canvas scene's frame, encoded: each of `times` drawn and averaged.
window.__frame = async (frame, times) => {
  if (times.length === 1 && config.supersample === 1) {
    await drawAt(times[0], frame);
    return encode(canvas);
  }
  const sum = averager();
  sum.begin();
  for (const time of times) {
    await drawAt(time, frame);
    sum.add(canvas, 1 / times.length);
  }
  return encode(sum.finish());
};

// A DOM scene is drawn at each sample's time and captured from outside the page.
window.__seek = drawAt;

// The average of a DOM scene's captured samples, each a PNG in base64.
window.__average = async (shots) => {
  const sum = averager();
  sum.begin();
  for (const shot of shots) {
    const blob = await (await fetch(`data:image/png;base64,${shot}`)).blob();
    const bitmap = await createImageBitmap(blob, { premultiplyAlpha: "premultiply" });
    sum.add(bitmap, 1 / shots.length);
    bitmap.close();
  }
  return encode(sum.finish());
};

try {
  await loadFaces();
  const scene = await import(config.sceneUrl);
  root.style.width = `${config.width}px`;
  root.style.height = `${config.height}px`;
  if (scene.kind === "canvas") {
    canvas = document.createElement("canvas");
    canvas.width = config.width * config.supersample;
    canvas.height = config.height * config.supersample;
    canvas.style.width = `${config.width}px`;
    canvas.style.height = `${config.height}px`;
    root.appendChild(canvas);
  }
  await document.fonts.ready;
  draw = await scene.default({
    w: config.width,
    h: config.height,
    fps: config.fps,
    frames: config.frames,
    duration: config.duration,
    ss: config.supersample,
    args: config.args,
    canvas,
    root,
    lib,
    image,
    video,
    seek,
    icon,
    script,
  });
  await document.fonts.ready;
  window.__settle.resolve(true);
} catch (error) {
  window.__settle.reject(error);
}
