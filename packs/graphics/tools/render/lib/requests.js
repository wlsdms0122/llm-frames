import { createHash } from "node:crypto";
import { readdir, stat } from "node:fs/promises";
import { basename, dirname, extname, join } from "node:path";
import { pathToFileURL } from "node:url";
import { frameCount } from "../page/common/sampling.js";
import { Stop, quoted } from "./stop.js";

export const TOOL = "graphics/render";
const KEYS = ["tool", "scene", "duration", "size", "fps", "args", "quality"];
const QUALITY_KEYS = ["supersample", "blur", "shutter", "draft"];
// A glTF or Lottie file names files beside it, which change its picture as much as it does.
const FOLDER_FILES = [".gltf", ".json"];
const FOLDER_DEPTH = 4;
const FOLDER_LIMIT = 4000;

// Every request for this tool in `value`, each with the object that holds it, its key there, the sequence object it
// stands in and its place in the document.
export function collect(value, sequence = value, where = "", found = []) {
  if (Array.isArray(value)) {
    value.forEach((member, index) => {
      if (member && typeof member === "object" && member.tool === TOOL) {
        found.push({ holder: value, key: index, request: member, sequence, where: `${where}[${index}]` });
      } else {
        collect(member, sequence, `${where}[${index}]`, found);
      }
    });
  } else if (value && typeof value === "object") {
    const inner = value.kind === "sequence" ? value : sequence;
    for (const [key, member] of Object.entries(value)) {
      if (key === "metadata") continue;
      const place = where ? `${where}.${key}` : key;
      if (member && typeof member === "object" && !Array.isArray(member) && member.tool === TOOL) {
        found.push({ holder: value, key, request: member, sequence: inner, where: place });
      } else {
        collect(member, inner, place, found);
      }
    }
  }
  return found;
}

function isNumber(value) {
  return typeof value === "number" && Number.isFinite(value);
}

function wholeNumber(value, low, high) {
  return Number.isInteger(value) && value >= low && value <= high;
}

async function scene(name, scenes, where) {
  const names = (await readdir(scenes)).filter((file) => file.endsWith(".js")).map((file) => file.slice(0, -3)).sort();
  if (typeof name !== "string" || !names.includes(name)) {
    throw new Stop(`${where}.scene: unknown scene ${quoted(name)}. The scenes are ${names.join(", ")}`);
  }
  return import(pathToFileURL(join(scenes, `${name}.js`)).href);
}

function frame(request, key, sequence, where) {
  const format = sequence.format && typeof sequence.format === "object" ? sequence.format : {};
  const value = key in request ? request[key] : format[key];
  if (key === "size") {
    if (Array.isArray(value) && value.length === 2 && value.every((side) => wholeNumber(side, 1, 16384))) return value;
    throw new Stop(
      `${where}: the picture's size is the request's "size" [width, height] or the format size of the sequence it is ` +
        `in, and neither is two whole numbers of pixels above 0`,
    );
  }
  if (isNumber(value) && value > 0) return value;
  throw new Stop(`${where}: the frame rate is the request's "fps" or the format fps of the sequence it is in, and neither is a rate above 0`);
}

// The arguments checked against the scene's defaults: a key the scene does not take stops, and so does a value of
// another type than a default of number, string or boolean.
function checkedArguments(args, defaults, where) {
  if (args === undefined) return {};
  if (!args || typeof args !== "object" || Array.isArray(args)) {
    throw new Stop(`${where}.args: expected an object, found ${quoted(args)}`);
  }
  for (const [key, value] of Object.entries(args)) {
    if (!(key in defaults)) {
      throw new Stop(`${where}.args: unknown key ${quoted(key)}. Allowed: ${Object.keys(defaults).sort().join(", ")}`);
    }
    const expected = defaults[key];
    if (["number", "string", "boolean"].includes(typeof expected) && typeof value !== typeof expected) {
      throw new Stop(`${where}.args.${key}: expected a ${typeof expected}, found ${quoted(value)}`);
    }
  }
  return args;
}

function quality(request, defaults, where) {
  const given = request.quality ?? {};
  if (!given || typeof given !== "object" || Array.isArray(given)) {
    throw new Stop(`${where}.quality: expected an object, found ${quoted(given)}`);
  }
  for (const key of Object.keys(given)) {
    if (!QUALITY_KEYS.includes(key)) throw new Stop(`${where}.quality: unknown key ${quoted(key)}. Allowed: ${QUALITY_KEYS.join(", ")}`);
  }
  const { supersample = defaults.supersample, blur = defaults.blur, shutter = 0.5, draft = false } = given;
  if (!wholeNumber(supersample, 1, 4)) throw new Stop(`${where}.quality.supersample: expected a whole number from 1 to 4, found ${quoted(supersample)}`);
  if (!wholeNumber(blur, 1, 32)) throw new Stop(`${where}.quality.blur: expected a whole number from 1 to 32, found ${quoted(blur)}`);
  if (!isNumber(shutter) || shutter < 0 || shutter > 1) throw new Stop(`${where}.quality.shutter: expected a number from 0 to 1, found ${quoted(shutter)}`);
  if (typeof draft !== "boolean") throw new Stop(`${where}.quality.draft: expected true or false, found ${quoted(draft)}`);
  return draft ? { supersample: 1, blur: 1, shutter } : { supersample, blur, shutter };
}

async function fileStamp(file) {
  const info = await stat(file);
  return { file, size: info.size, modified: info.mtimeMs };
}

async function folderStamps(directory, depth, stamps) {
  if (depth > FOLDER_DEPTH || stamps.length >= FOLDER_LIMIT) return;
  const entries = await readdir(directory, { withFileTypes: true }).catch(() => []);
  for (const entry of entries.sort((a, b) => (a.name < b.name ? -1 : 1))) {
    if (stamps.length >= FOLDER_LIMIT) return;
    const path = join(directory, entry.name);
    if (entry.isDirectory()) await folderStamps(path, depth + 1, stamps);
    else if (entry.isFile()) stamps.push(await fileStamp(path));
  }
}

// `value` with each absolute path of an existing file replaced by the URL the page reads it at, the directory it is
// in served whole so the files it names beside it are found. Each file's stamp goes into `stamps`.
async function located(value, mounts, stamps) {
  if (typeof value === "string" && value.startsWith("/")) {
    const info = await stat(value).catch(() => null);
    if (!info?.isFile()) return value;
    const directory = dirname(value);
    if (!mounts.includes(directory)) mounts.push(directory);
    stamps.push(await fileStamp(value));
    if (FOLDER_FILES.includes(extname(value).toLowerCase())) await folderStamps(directory, 1, stamps);
    return `/a/${mounts.indexOf(directory)}/${encodeURIComponent(basename(value))}`;
  }
  if (Array.isArray(value)) return Promise.all(value.map((member) => located(member, mounts, stamps)));
  if (value && typeof value === "object") {
    const entries = await Promise.all(Object.entries(value).map(async ([key, member]) => [key, await located(member, mounts, stamps)]));
    return Object.fromEntries(entries);
  }
  return value;
}

// What one request draws: its scene, picture, frames, quality and arguments, the directories its files are served
// from, and the cache key all of them and `code` make.
export async function plan({ request, sequence, where }, { scenes, code, mounts }) {
  for (const key of Object.keys(request)) {
    if (!KEYS.includes(key)) throw new Stop(`${where}: unknown key ${quoted(key)}. Allowed: ${KEYS.join(", ")}`);
  }
  if (!("scene" in request)) throw new Stop(`${where}: a request needs "scene"`);
  const module = await scene(request.scene, scenes, where);
  if (!isNumber(request.duration) || request.duration <= 0) {
    throw new Stop(`${where}.duration: expected seconds above 0, found ${quoted(request.duration)}`);
  }
  const [width, height] = frame(request, "size", sequence, where);
  const fps = frame(request, "fps", sequence, where);
  const args = checkedArguments(request.args, module.defaults, where);
  const settings = quality(request, module.quality, where);
  const stamps = [];
  const pageArgs = await located(args, mounts, stamps);
  const frames = frameCount(request.duration, fps);
  const key = createHash("sha256")
    .update(JSON.stringify({ code, scene: request.scene, size: [width, height], fps, frames, args, quality: settings, stamps }))
    .digest("hex")
    .slice(0, 16);
  return {
    where,
    scene: request.scene,
    kind: module.kind,
    encoding: module.opaque ? "jpeg" : "png",
    width,
    height,
    fps,
    frames,
    duration: request.duration,
    args: pageArgs,
    ...settings,
    key,
  };
}
