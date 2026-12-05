import { readdir, realpath, stat } from "node:fs/promises";
import { basename, dirname, extname, join } from "node:path";
import { pathToFileURL } from "node:url";
import { frameCount } from "../page/common/sampling.js";
import { cacheKey } from "./cache.js";
import { Stop, quoted } from "./stop.js";

export const TOOL = "graphics/render";
const KEYS = ["tool", "scene", "duration", "size", "fps", "args", "quality"];
const QUALITY_KEYS = ["supersample", "blur", "shutter", "draft"];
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

export async function sceneNames(scenes) {
  return (await readdir(scenes)).filter((file) => file.endsWith(".js")).map((file) => file.slice(0, -3)).sort();
}

// The scene `name` names, a scene of the tool or the absolute path of a scene module: its module, checked, and the URL
// the page imports it from. A module's directory is served, and the stamps of the module and the files beside it go
// into `stamps`.
async function scene(name, { scenes, mounts, stamps }, where) {
  if (typeof name === "string" && name.startsWith("/")) {
    const info = await stat(name).catch(() => null);
    if (!info?.isFile()) throw new Stop(`${where}.scene: no file is at ${name}`);
    if (extname(name) !== ".js") throw new Stop(`${where}.scene: ${name} is not a scene module, a .js file`);
    let module;
    try {
      module = await import(pathToFileURL(name).href);
    } catch (error) {
      throw new Stop(`${where}.scene: ${name}: ${error.message}`);
    }
    checkedScene(module, `${where}.scene: ${name}`);
    const directory = dirname(name);
    if (!mounts.includes(directory)) mounts.push(directory);
    await folderStamps(directory, `${where}.scene`, stamps);
    return { module, url: `/a/${mounts.indexOf(directory)}/${encodeURIComponent(basename(name))}` };
  }
  const names = await sceneNames(scenes);
  if (typeof name !== "string" || !names.includes(name)) {
    throw new Stop(`${where}.scene: unknown scene ${quoted(name)}. The scenes are ${names.join(", ")}, or the absolute path of a scene module`);
  }
  const module = await import(pathToFileURL(join(scenes, `${name}.js`)).href);
  return { module, url: `/p/scenes/${name}.js` };
}

// Stops unless the scene module `module` exports what a scene does: `kind`, `quality`, `defaults`, the optional
// `files` and `opaque`, and a default function.
function checkedScene(module, place) {
  const { kind, quality, defaults, files, opaque } = module;
  if (kind !== "canvas" && kind !== "dom") throw new Stop(`${place}: kind: expected "canvas" or "dom", found ${quoted(kind)}`);
  if (!quality || typeof quality !== "object" || !wholeNumber(quality.supersample, 1, 4) || !wholeNumber(quality.blur, 1, 32)) {
    throw new Stop(`${place}: quality: expected {supersample, blur}, whole numbers from 1 to 4 and from 1 to 32, found ${quoted(quality)}`);
  }
  if (!defaults || typeof defaults !== "object" || Array.isArray(defaults)) {
    throw new Stop(`${place}: defaults: expected an object, found ${quoted(defaults)}`);
  }
  const extensions = (value) => Array.isArray(value) && value.every((extension) => typeof extension === "string");
  if (files !== undefined && (!files || typeof files !== "object" || !Object.values(files).every(extensions))) {
    throw new Stop(`${place}: files: expected an object of argument names to lists of extensions, found ${quoted(files)}`);
  }
  if (opaque !== undefined && typeof opaque !== "boolean") throw new Stop(`${place}: opaque: expected true or false, found ${quoted(opaque)}`);
  if (typeof module.default !== "function") throw new Stop(`${place}: the default export: expected a function, found ${typeof module.default}`);
}

// The request's value of `key`, or the sequence's format value where the request has none.
function formatValue(request, sequence, key) {
  const format = sequence.format && typeof sequence.format === "object" ? sequence.format : {};
  return key in request ? request[key] : format[key];
}

function size(request, sequence, where) {
  const value = formatValue(request, sequence, "size");
  if (Array.isArray(value) && value.length === 2 && value.every((side) => wholeNumber(side, 1, 16384))) return value;
  throw new Stop(
    `${where}: the picture's size is the request's "size" [width, height] or the format size of the sequence it is ` +
      `in, and neither is two whole numbers of pixels above 0`,
  );
}

function fps(request, sequence, where) {
  const value = formatValue(request, sequence, "fps");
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

// Pushes the stamp of every file under `directory`, at any depth and through symbolic links, as the server serves them
// all. A directory of more than FOLDER_LIMIT files stops at `place`.
async function folderStamps(directory, place, stamps) {
  const files = [];
  const walked = new Set();
  const walk = async (folder) => {
    const real = await realpath(folder);
    if (walked.has(real)) return;
    walked.add(real);
    for (const name of await readdir(folder).catch(() => [])) {
      const path = join(folder, name);
      const info = await stat(path).catch(() => null);
      if (info?.isDirectory()) await walk(path);
      else if (info?.isFile() && files.push(path) > FOLDER_LIMIT) {
        throw new Stop(`${place}: the folder ${directory} holds more than ${FOLDER_LIMIT} files, which the cache key reads. Keep it in a folder of its own`);
      }
    }
  };
  await walk(directory);
  for (const file of files.sort()) stamps.push(await fileStamp(file));
}

// `args` with each file the scene takes (`files`), given as an absolute path, replaced by the URL the page reads it at.
// The directory the file is in is served whole, so the files it names beside it are found. Each file's stamp goes into
// `stamps`, and for a file that reads the files beside it, their stamps too.
async function located(args, files, mounts, stamps, where) {
  const served = { ...args };
  for (const [key, readsBeside] of Object.entries(files)) {
    const path = args[key];
    if (typeof path !== "string" || !path.startsWith("/")) continue;
    const info = await stat(path).catch(() => null);
    if (!info?.isFile()) throw new Stop(`${where}.args.${key}: no file is at ${path}`);
    const directory = dirname(path);
    if (!mounts.includes(directory)) mounts.push(directory);
    stamps.push(await fileStamp(path));
    if (readsBeside.includes(extname(path).toLowerCase())) await folderStamps(directory, `${where}.args.${key}`, stamps);
    served[key] = `/a/${mounts.indexOf(directory)}/${encodeURIComponent(basename(path))}`;
  }
  return served;
}

// What one request draws, checked: its scene and the URL the page imports it from, picture, quality and arguments, and
// the directories its scene module and files are served from. Its `frames` are counted where it gives `duration`, and
// are null where it does not.
export async function plan({ request, sequence, where }, { scenes, mounts }) {
  for (const key of Object.keys(request)) {
    if (!KEYS.includes(key)) throw new Stop(`${where}: unknown key ${quoted(key)}. Allowed: ${KEYS.join(", ")}`);
  }
  if (!("scene" in request)) throw new Stop(`${where}: a request needs "scene"`);
  const stamps = [];
  const { module, url } = await scene(request.scene, { scenes, mounts, stamps }, where);
  if ("duration" in request && (!isNumber(request.duration) || request.duration <= 0)) {
    throw new Stop(`${where}.duration: expected seconds above 0, found ${quoted(request.duration)}`);
  }
  const [width, height] = size(request, sequence, where);
  const rate = fps(request, sequence, where);
  const args = checkedArguments(request.args, module.defaults, where);
  const settings = quality(request, module.quality, where);
  const pageArgs = await located(args, module.files ?? {}, mounts, stamps, where);
  return {
    where,
    scene: request.scene,
    sceneUrl: url,
    kind: module.kind,
    encoding: module.opaque ? "jpeg" : "png",
    width,
    height,
    fps: rate,
    frames: "duration" in request ? frameCount(request.duration, rate) : null,
    args,
    pageArgs,
    takesFont: "font" in module.defaults && !("font" in args),
    stamps,
    ...settings,
  };
}

// `plan` completed with what frames reports of the request: the theme of its sequence, `{colors, font}` with `font` a
// CSS font-family list, which the page reads and which is the scene's `font` where it takes one and the request gives
// none, the faces of the pack fonts that font is set in, which the page loads, each with its file's size and
// modification time, and where the request gives no `duration`, the seconds its clip plays. The cache key is made of
// all of it and `code`.
export function completed(plan, { theme, faces, duration }, code) {
  const frames = plan.frames ?? frameCount(duration, plan.fps);
  const { args, pageArgs, takesFont, stamps, ...drawn } = plan;
  const { scene, width, height, fps, supersample, blur, shutter } = plan;
  const key = cacheKey(
    JSON.stringify({ code, scene, size: [width, height], fps, frames, args, quality: { supersample, blur, shutter }, stamps, theme, faces }),
  );
  return {
    ...drawn,
    frames,
    duration: frames / plan.fps,
    args: takesFont ? { ...pageArgs, font: theme.font } : pageArgs,
    colors: theme.colors,
    faces,
    key,
  };
}
