import { mkdtemp, readFile, realpath, rm, stat, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { basename, dirname, join } from "node:path";
import { Stop } from "./stop.js";

const COLLECTION = "ttcf";
const CFF = 0x4f54544f;
const CHECKSUM_MAGIC = 0xb1b0afba;
// The CSS font-stretch of each OS/2 width class, 1 to 9.
const STRETCH = ["50%", "62.5%", "75%", "87.5%", "100%", "112.5%", "125%", "150%", "200%"];

// The faces `theme --faces` printed, each with the size and modification time of its file, which go into the cache
// key so that a changed font file draws again.
export async function stampedFaces(faces) {
  return Promise.all(
    faces.map(async ({ family, name, file, weight, width, style }) => {
      const info = await stat(file).catch((error) => {
        throw new Stop(`cannot read the font file ${file}: ${error.message}`);
      });
      return { family, name, file, weight, width, style, size: info.size, modified: info.mtimeMs };
    }),
  );
}

// The CSS font-stretch of the OS/2 width class `width`, held to 1 to 9.
export function stretch(width) {
  return STRETCH[Math.min(Math.max(width, 1), 9) - 1];
}

// The pack font faces the pages load, each served at a URL: a single-face file from its own directory, and a face of
// a collection, which a page's FontFace reads only the first face of, written out of it as a font of its own into a
// directory of the render's. Each directory is pushed onto `mounts`, which the server serves.
export class FaceFiles {
  constructor(mounts) {
    this.mounts = mounts;
    this.directory = null;
    this.written = 0;
    this.urls = new Map();
  }

  // The URL `face` is served at. A collection that holds no face of its PostScript name stops.
  async served({ file, name }) {
    const key = JSON.stringify([file, name]);
    if (!this.urls.has(key)) this.urls.set(key, this.serve(file, name));
    return this.urls.get(key);
  }

  async serve(file, name) {
    const bytes = await readFile(file).catch((error) => {
      throw new Stop(`cannot read the font file ${file}: ${error.message}`);
    });
    if (bytes.toString("latin1", 0, 4) !== COLLECTION) return this.mounted(dirname(file), basename(file));
    const font = extracted(bytes, name, file);
    const written = `${this.written++}.${font.readUInt32BE(0) === CFF ? "otf" : "ttf"}`;
    this.directory ??= mkdtemp(join(tmpdir(), "graphics-render-faces-")).then(realpath);
    const directory = await this.directory;
    await writeFile(join(directory, written), font);
    return this.mounted(directory, written);
  }

  mounted(directory, file) {
    if (!this.mounts.includes(directory)) this.mounts.push(directory);
    return `/a/${this.mounts.indexOf(directory)}/${encodeURIComponent(file)}`;
  }

  async close() {
    const directory = await this.directory?.catch(() => null);
    if (directory) await rm(directory, { recursive: true, force: true });
  }
}

// The face of the collection `bytes` whose PostScript name is `name`, as a single-face font: its table directory and
// tables copied out.
function extracted(bytes, name, file) {
  const count = bytes.readUInt32BE(8);
  for (let index = 0; index < count; index++) {
    const face = sfntTables(bytes, bytes.readUInt32BE(12 + index * 4));
    const names = face.tables.find((table) => table.tag === "name");
    if (names && postScriptName(names.data) === name) return sfnt(face.version, face.tables);
  }
  throw new Stop(`the font file ${file} holds no face named ${name}`);
}

// The sfnt version and the tables, `{tag, data}`, of the font whose table directory is at `offset` in `bytes`.
function sfntTables(bytes, offset) {
  const count = bytes.readUInt16BE(offset + 4);
  const tables = [];
  for (let index = 0; index < count; index++) {
    const record = offset + 12 + index * 16;
    const start = bytes.readUInt32BE(record + 8);
    tables.push({ tag: bytes.toString("latin1", record, record + 4), data: bytes.subarray(start, start + bytes.readUInt32BE(record + 12)) });
  }
  return { version: bytes.readUInt32BE(offset), tables };
}

// The PostScript name, name ID 6, a `name` table gives, or null where it gives none.
function postScriptName(table) {
  const count = table.readUInt16BE(2);
  const storage = table.readUInt16BE(4);
  for (let index = 0; index < count; index++) {
    const record = 6 + index * 12;
    if (table.readUInt16BE(record + 6) !== 6) continue;
    const platform = table.readUInt16BE(record);
    const start = storage + table.readUInt16BE(record + 10);
    const text = table.subarray(start, start + table.readUInt16BE(record + 8));
    return platform === 1 ? text.toString("latin1") : Buffer.from(text).swap16().toString("utf16le");
  }
  return null;
}

// A single-face font of sfnt version `version` and `tables`, `{tag, data}`, with the table checksums and the `head`
// table's checksum adjustment set.
function sfnt(version, tables) {
  const sorted = [...tables].sort((a, b) => (a.tag < b.tag ? -1 : a.tag > b.tag ? 1 : 0));
  const power = 2 ** Math.floor(Math.log2(sorted.length));
  const header = Buffer.alloc(12 + sorted.length * 16);
  header.writeUInt32BE(version, 0);
  header.writeUInt16BE(sorted.length, 4);
  header.writeUInt16BE(power * 16, 6);
  header.writeUInt16BE(Math.log2(power), 8);
  header.writeUInt16BE(sorted.length * 16 - power * 16, 10);
  const parts = [header];
  let offset = header.length;
  let headAt = null;
  sorted.forEach(({ tag, data }, index) => {
    const copy = Buffer.alloc(Math.ceil(data.length / 4) * 4);
    data.copy(copy);
    if (tag === "head") {
      copy.writeUInt32BE(0, 8);
      headAt = offset;
    }
    const record = 12 + index * 16;
    header.write(tag, record, "latin1");
    header.writeUInt32BE(checksum(copy), record + 4);
    header.writeUInt32BE(offset, record + 8);
    header.writeUInt32BE(data.length, record + 12);
    parts.push(copy);
    offset += copy.length;
  });
  const font = Buffer.concat(parts);
  if (headAt !== null) font.writeUInt32BE((CHECKSUM_MAGIC - checksum(font)) >>> 0, headAt + 8);
  return font;
}

// The sum of `data`'s 32-bit big-endian words, its length a multiple of 4, modulo 2^32.
function checksum(data) {
  let sum = 0;
  for (let at = 0; at < data.length; at += 4) sum = (sum + data.readUInt32BE(at)) >>> 0;
  return sum;
}
