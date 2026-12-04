import { execFile } from "node:child_process";
import { rmSync } from "node:fs";
import { mkdtemp, readFile, readdir, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { inflateSync } from "node:zlib";

export const TOOL = join(dirname(fileURLToPath(import.meta.url)), "../../../packs/graphics/tools/render");
export const RENDER = join(TOOL, "render");
// The frames the tool asks, as frames gives it in FRAMES_EXECUTABLE, built by `swift build -c release` in source/frames.
export const FRAMES = join(dirname(fileURLToPath(import.meta.url)), "../../frames/.build/release/frames");
// An empty FRAMES_HOME, so frames finds no pack installed for the user.
const HOME = await mkdtemp(join(tmpdir(), "graphics-test-home-"));
process.on("exit", () => rmSync(HOME, { recursive: true, force: true }));

export async function temporary() {
  return mkdtemp(join(tmpdir(), "graphics-test-"));
}

export async function remove(path) {
  await rm(path, { recursive: true, force: true });
}

// Runs the tool on `document` with `options` as frames runs it, and gives its exit code, standard output and standard
// error.
export function run(document, options = []) {
  const env = { ...process.env, FRAMES_EXECUTABLE: FRAMES, FRAMES_HOME: HOME };
  return new Promise((resolve) => {
    const child = execFile(RENDER, [...options, "-"], { env, maxBuffer: 64 * 1024 * 1024 }, (error, stdout, stderr) => {
      resolve({ code: error ? error.code : 0, stdout, stderr });
    });
    child.stdin.end(JSON.stringify(document));
  });
}

// A document of one media clip whose media is `request`.
export function documentOf(request, format = { size: [320, 180], fps: 30 }) {
  return { kind: "sequence", format, storyline: [{ kind: "media", media: { tool: "graphics/render", ...request } }] };
}

// Draws `request` into `cache` and gives the directory of its frames and their file names.
export async function draw(request, cache, options = [], format = undefined) {
  const result = await run(documentOf(request, format), ["--cache", cache, ...options]);
  if (result.code !== 0) throw new Error(result.stderr);
  const directory = JSON.parse(result.stdout).storyline[0].media.directory;
  return { directory, files: (await readdir(directory)).sort(), stderr: result.stderr };
}

// The pixels of an 8-bit RGBA or RGB PNG, not interlaced: {width, height, channels, data}, rows top first.
export async function png(file) {
  const bytes = await readFile(file);
  let offset = 8;
  let width = 0;
  let height = 0;
  let channels = 0;
  const parts = [];
  while (offset < bytes.length) {
    const length = bytes.readUInt32BE(offset);
    const type = bytes.toString("latin1", offset + 4, offset + 8);
    const body = bytes.subarray(offset + 8, offset + 8 + length);
    if (type === "IHDR") {
      width = body.readUInt32BE(0);
      height = body.readUInt32BE(4);
      if (body[8] !== 8 || body[12] !== 0) throw new Error(`${file}: only 8-bit PNGs without interlacing are read`);
      channels = { 2: 3, 6: 4 }[body[9]];
      if (!channels) throw new Error(`${file}: colour type ${body[9]} is not read`);
    } else if (type === "IDAT") {
      parts.push(body);
    }
    offset += 12 + length;
  }
  const raw = inflateSync(Buffer.concat(parts));
  const stride = width * channels;
  const data = new Uint8Array(height * stride);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    for (let x = 0; x < stride; x++) {
      const left = x >= channels ? data[y * stride + x - channels] : 0;
      const up = y > 0 ? data[(y - 1) * stride + x] : 0;
      const corner = y > 0 && x >= channels ? data[(y - 1) * stride + x - channels] : 0;
      let value = line[x];
      if (filter === 1) value += left;
      else if (filter === 2) value += up;
      else if (filter === 3) value += (left + up) >> 1;
      else if (filter === 4) {
        const estimate = left + up - corner;
        const distances = [Math.abs(estimate - left), Math.abs(estimate - up), Math.abs(estimate - corner)];
        value += distances[0] <= distances[1] && distances[0] <= distances[2] ? left : distances[1] <= distances[2] ? up : corner;
      }
      data[y * stride + x] = value & 255;
    }
  }
  return { width, height, channels, data };
}

export function pixel(image, x, y) {
  const at = (y * image.width + x) * image.channels;
  return Array.from(image.data.subarray(at, at + image.channels));
}

// The number of pixels whose alpha is above `threshold`.
export function covered(image, threshold = 0) {
  let count = 0;
  for (let at = 3; at < image.data.length; at += 4) if (image.data[at] > threshold) count++;
  return count;
}
