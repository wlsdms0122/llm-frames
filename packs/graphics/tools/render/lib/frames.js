import { execFile } from "node:child_process";
import { mkdir, mkdtemp, realpath, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { stampedFaces } from "./fonts.js";
import { TOOL, collect } from "./requests.js";
import { Stop, quoted } from "./stop.js";

const DAY = 86400;
const AREA_KEYS = ["area", "crop"];
const AREA = [0, 0, 1, 1];
// A PNG of one transparent pixel.
const PIXEL = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=", "base64");

// What the frames command `command`, `[name, path, ...options]` about the copy at `path`, prints as JSON, run with the
// global options frames gave the tool. A failure names the command without the copy's path.
function report(executable, globals, command) {
  const [name, , ...options] = command;
  const written = ["frames", name, ...options].join(" ");
  return new Promise((resolve, reject) => {
    execFile(executable, [...globals, ...command], { maxBuffer: 256 * 1024 * 1024 }, (error, stdout, stderr) => {
      if (error) reject(new Stop(`${written} failed: ${stderr.trim() || error.message}`));
      else resolve(stdout);
    });
  }).then(JSON.parse);
}

// A placeholder medium in `directory`: an image sequence of one transparent frame that lasts `seconds`.
async function placeholder(directory, seconds) {
  await mkdir(directory);
  await writeFile(join(directory, "00000.png"), PIXEL);
  return { kind: "imageSequence", directory, fps: 1 / seconds };
}

// Gives every request for another tool in `value` a value that changes no fact the tool reads, or stops: a clip's
// motion is removed, an area is a placeholder rectangle and a medium is `medium`. `medium` is null while a request of
// the tool takes its length from its clip, whose window such a medium may set, and a medium request then stops.
function settleOthers(value, where, medium) {
  const entries = Array.isArray(value) ? value.entries() : value && typeof value === "object" ? Object.entries(value) : [];
  for (const [key, member] of entries) {
    if (key === "metadata" && !Array.isArray(value)) continue;
    const place = Array.isArray(value) ? `${where}[${key}]` : where ? `${where}.${key}` : key;
    if (!(member && typeof member === "object" && !Array.isArray(member) && "tool" in member)) {
      settleOthers(member, place, medium);
    } else if (key === "motion") {
      delete value[key];
    } else if (AREA_KEYS.includes(key)) {
      value[key] = AREA;
    } else if (key === "media" && medium) {
      value[key] = medium;
    } else if (key === "media") {
      throw new Stop(
        `${place}: a request for ${quoted(member.tool)} is not filled yet, and a request for ${TOOL} without "duration" ` +
          `takes its length from the clip it plays in, whose times that media may set: fill it first, or write "duration"`,
      );
    } else {
      throw new Stop(`${place}: a request for ${quoted(member.tool)} stands where ${TOOL} has no value to ask frames about the document with, so it is filled first`);
    }
  }
}

// The clip each placeholder directory is the media of, with the place of the compound clip or template instance whose
// sequence it lies in, null for the document's own, in a `timeline --json` report.
function playing(timeline, nested = null, found = new Map()) {
  for (const entry of [...timeline.storyline, ...timeline.clips]) {
    if (typeof entry.media === "string" && !found.has(entry.media)) found.set(entry.media, { entry, nested });
    if (entry.nested) playing(entry.nested, entry.place, found);
  }
  return found;
}

function family(name) {
  return `"${name.replace(/["\\]/g, "\\$&")}"`;
}

// The theme's colours and its font as a CSS font-family list, from what `theme` printed.
function themeOf({ colors, font }) {
  return { colors, font: font.map(family).join(", ") };
}

// For each of `found`, the requests of the tool in `document`, planned as `plans`: the theme of the sequence it lies
// in, the faces of the pack fonts that theme's font is set in (`stampedFaces`), and where it gives no `duration`, the
// end of the media range its clip plays. frames is asked about a copy of the document in which each request is an
// image sequence of one frame that lasts the request's frames, or a day where it gives no `duration`: `timeline
// --json` once, and `theme` and `theme --faces` once for each sequence that holds a request, each with the template
// arguments at `args`, an absolute path or null.
export async function sequenceFacts(document, found, plans, globals, args) {
  const executable = process.env.FRAMES_EXECUTABLE;
  if (!executable) throw new Stop(`FRAMES_EXECUTABLE is not set: the tool is run by frames, as frames ${TOOL}`);
  const directory = await realpath(await mkdtemp(join(tmpdir(), "graphics-render-")));
  try {
    const copy = JSON.parse(JSON.stringify(document));
    const folders = [];
    for (const [index, each] of collect(copy).entries()) {
      const { frames, fps } = plans[index];
      folders.push(join(directory, String(index)));
      each.holder[each.key] = await placeholder(folders[index], frames === null ? DAY : frames / fps);
    }
    const lengthless = plans.some((each) => each.frames === null);
    settleOthers(copy, "", lengthless ? null : await placeholder(join(directory, "other"), DAY));
    const path = join(directory, "document.json");
    await writeFile(path, JSON.stringify(copy));

    const given = args === null ? [] : ["--args", args];
    const clips = playing(await report(executable, globals, ["timeline", path, "--json", ...given]));
    const themes = new Map();
    const facts = [];
    for (const [index, folder] of folders.entries()) {
      const { entry, nested } = clips.get(folder) ?? { entry: null, nested: null };
      if (!themes.has(nested)) {
        const command = ["theme", path, ...(nested === null ? [] : ["--nested", nested]), ...given];
        const [theme, { faces }] = await Promise.all([
          report(executable, globals, command),
          report(executable, globals, [...command, "--faces"]),
        ]);
        themes.set(nested, { theme: themeOf(theme), faces: await stampedFaces(faces) });
      }
      const duration = plans[index].frames === null ? length(entry, found[index].where) : null;
      facts.push({ ...themes.get(nested), duration });
    }
    return facts;
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
}

// The seconds a request without `duration` lasts: the end of the media range its clip plays, from the clip's `source`.
function length(entry, where) {
  if (entry === null) throw new Stop(`${where}: no clip plays the request, so the scene's length is not known: write "duration"`);
  if (entry.source[1] === null) {
    throw new Stop(`${entry.place}.media: duration: the clip plays its media to the media's own end, so the scene's length is not known: write "duration"`);
  }
  return entry.source[1];
}
