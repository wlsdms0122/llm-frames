import assert from "node:assert/strict";
import { copyFile, mkdir, readFile, readdir, utimes, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { pixel, png, remove, run, temporary } from "./support.js";

const FORMAT = { size: [8, 8], fps: 10 };
const GREEN = [0, 255, 0, 255];

// A canvas scene that fills the picture green where its `font` is `expected`, and red where it is not.
const FONT_SCENE = `export const kind = "canvas";
export const quality = { supersample: 1, blur: 1 };
export const defaults = { font: "", expected: "" };

export default async function check({ canvas, args }) {
  const context = canvas.getContext("2d");
  return () => {
    context.fillStyle = args.font === args.expected ? "#00FF00" : "#FF0000";
    context.fillRect(0, 0, canvas.width, canvas.height);
  };
}
`;

// A canvas scene that fills the picture green where the page has loaded `faces` font faces, of the CSS font-stretch
// `stretch` where it is given, and red where it has not.
const FACES_SCENE = `export const kind = "canvas";
export const quality = { supersample: 1, blur: 1 };
export const defaults = { faces: 0, stretch: "" };

export default async function faces({ canvas, args }) {
  const context = canvas.getContext("2d");
  const loaded = [...document.fonts].filter((face) => face.status === "loaded" && (!args.stretch || face.stretch === args.stretch)).length;
  return () => {
    context.fillStyle = loaded === args.faces ? "#00FF00" : "#FF0000";
    context.fillRect(0, 0, canvas.width, canvas.height);
  };
}
`;

// A canvas scene that fills the picture with its `fill`, a theme colour's name or CSS.
const FILL_SCENE = `import { color } from "graphics/color.js";

export const kind = "canvas";
export const quality = { supersample: 1, blur: 1 };
export const defaults = { fill: "#000000" };

export default async function fill({ canvas, args }) {
  const context = canvas.getContext("2d");
  const paint = color(args.fill ?? defaults.fill, "fill");
  return () => {
    context.fillStyle = paint;
    context.fillRect(0, 0, canvas.width, canvas.height);
  };
}
`;

function request(scene, fields = {}) {
  return { tool: "graphics/render", scene, ...fields };
}

function sequence(storyline, extra = {}) {
  return { kind: "sequence", format: FORMAT, ...extra, storyline };
}

describe("the theme and the length a request takes from frames", () => {
  let cache;
  let folder;
  let fontScene;
  let fillScene;
  before(async () => {
    cache = await temporary();
    folder = await temporary();
    await mkdir(join(folder, "font"));
    await mkdir(join(folder, "fill"));
    fontScene = join(folder, "font", "check.js");
    fillScene = join(folder, "fill", "fill.js");
    await writeFile(fontScene, FONT_SCENE);
    await writeFile(fillScene, FILL_SCENE);
  });
  after(async () => {
    await remove(cache);
    await remove(folder);
  });

  // Runs the tool on `document` and gives the filled document.
  async function filled(document, options = []) {
    const result = await run(document, ["--cache", cache, ...options]);
    assert.equal(result.code, 0, result.stderr);
    return JSON.parse(result.stdout);
  }

  async function firstFrame(media) {
    const files = (await readdir(media.directory)).sort();
    return png(join(media.directory, files[0]));
  }

  test("draws counter's accent in the colour a theme colour's name gives", async () => {
    // Given: a prefix in the accent, the theme colour "brand"
    const counter = request("counter", {
      duration: 0.1,
      size: [200, 120],
      args: { from: 1, to: 1, at: 0, prefix: "M", size: 90, color: "#000000", accent: "brand", enter: false, bump: false },
    });
    const document = sequence([{ kind: "media", media: counter }], { theme: { colors: { brand: "#FF0000" } } });

    // When
    const media = (await filled(document)).storyline[0].media;

    // Then: some opaque pixel is pure red
    const image = await firstFrame(media);
    let red = 0;
    for (let at = 0; at < image.data.length; at += 4) {
      if (image.data[at] === 255 && image.data[at + 1] === 0 && image.data[at + 2] === 0 && image.data[at + 3] === 255) red++;
    }
    assert.ok(red > 0, "no pixel is the theme's brand red");
  });

  test("stops on a colour that is neither a theme colour's name nor CSS, naming the argument and the theme's colours", async () => {
    // Given
    const document = sequence([{ kind: "media", media: request("counter", { duration: 0.1, args: { accent: "acent" } }) }]);

    // When
    const result = await run(document, ["--cache", cache]);

    // Then
    assert.equal(result.code, 1);
    assert.match(
      result.stderr,
      /storyline\[0\]\.media: the scene "counter" failed: accent: "acent" is neither a theme colour \(accent, background, shadow, text\) nor a CSS colour/,
    );
  });

  test("gives a scene module of the user's the theme's colours through color()", async () => {
    // Given
    const document = sequence([{ kind: "media", media: request(fillScene, { duration: 0.1, args: { fill: "ink" } }) }], {
      theme: { colors: { ink: "#00FF00" } },
    });

    // When
    const media = (await filled(document)).storyline[0].media;

    // Then
    assert.deepEqual(pixel(await firstFrame(media), 4, 4), GREEN);
  });

  test("gives a scene that takes `font` the document theme's font where the request gives none", async () => {
    // Given
    const args = { expected: `"Avenir Next", "Apple SD Gothic Neo"` };
    const document = sequence([{ kind: "media", media: request(fontScene, { duration: 0.1, args }) }], {
      theme: { font: ["Avenir Next", "Apple SD Gothic Neo"] },
    });

    // When
    const media = (await filled(document)).storyline[0].media;

    // Then
    assert.deepEqual(pixel(await firstFrame(media), 4, 4), GREEN);
  });

  test("gives the font of the theme --theme names, passed on to frames", async () => {
    // Given
    const theme = join(folder, "theme.json");
    await writeFile(theme, JSON.stringify({ font: ["Futura"] }));
    const document = sequence([{ kind: "media", media: request(fontScene, { duration: 0.1, args: { expected: `"Futura"` } }) }]);

    // When
    const media = (await filled(document, ["--theme", theme])).storyline[0].media;

    // Then
    assert.deepEqual(pixel(await firstFrame(media), 4, 4), GREEN);
  });

  test("gives a request in a nested sequence the font of that sequence's theme", async () => {
    // Given
    const inner = request(fontScene, { duration: 0.1, size: FORMAT.size, fps: FORMAT.fps, args: { expected: `"Gill Sans"` } });
    const nested = { kind: "sequence", theme: { font: ["Gill Sans"] }, storyline: [{ kind: "media", media: inner }] };
    const document = sequence([{ kind: "media", id: "outer", media: nested }], { theme: { font: ["Futura"] } });

    // When
    const media = (await filled(document)).storyline[0].media.storyline[0].media;

    // Then
    assert.deepEqual(pixel(await firstFrame(media), 4, 4), GREEN);
  });

  test("gives the request's own font over the theme's", async () => {
    // Given
    const args = { font: "serif", expected: "serif" };
    const document = sequence([{ kind: "media", media: request(fontScene, { duration: 0.1, args }) }], { theme: { font: ["Futura"] } });

    // When
    const media = (await filled(document)).storyline[0].media;

    // Then
    assert.deepEqual(pixel(await firstFrame(media), 4, 4), GREEN);
  });

  test("lasts, without `duration`, to the media end a connected clip's range plays", async () => {
    // Given: 1.5 s from media time 2 at speed 2, so to media time 5
    const clip = { kind: "media", at: [0.5, 2], in: 2, speed: 2, media: request(fillScene) };
    const document = sequence([{ kind: "solid", color: "#000000", duration: 3, connected: [clip] }]);

    // When
    const media = (await filled(document)).storyline[0].connected[0].media;

    // Then
    assert.equal(media.kind, "imageSequence");
    assert.equal((await readdir(media.directory)).length, 50);
  });

  test("lasts, without `duration`, to a storyline clip's `out`", async () => {
    // Given
    const document = sequence([{ kind: "media", out: 1.5, media: request(fillScene) }]);

    // When
    const media = (await filled(document)).storyline[0].media;

    // Then
    assert.equal((await readdir(media.directory)).length, 15);
  });

  test("lasts, without `duration`, to the `out` a template's argument in --args gives its clip", async () => {
    // Given: a template whose `length` sets the clip's `out`, 1 by default and 1.5 in the arguments
    const args = join(folder, "length-args.json");
    await writeFile(args, JSON.stringify({ length: 1.5 }));
    const document = sequence([{ kind: "media", out: { param: "length" }, media: request(fillScene) }], {
      params: { length: { type: "number", default: 1, description: "the clip's out" } },
    });

    // When
    const media = (await filled(document, ["--args", args])).storyline[0].media;

    // Then
    assert.equal((await readdir(media.directory)).length, 15);
  });

  test("stops without `duration` where its clip plays its media to the media's own end", async () => {
    // Given
    const document = sequence([{ kind: "media", id: "b", media: request(fillScene) }]);

    // When
    const result = await run(document, ["--cache", cache]);

    // Then
    assert.equal(result.code, 1);
    assert.match(
      result.stderr,
      /graphics\/render: storyline\[0\]#b\.media: duration: the clip plays its media to the media's own end, so the scene's length is not known: write "duration"/,
    );
  });

  test("stops on another tool's media request while a request has no `duration`, naming it", async () => {
    // Given
    const document = sequence([
      { kind: "media", media: { tool: "text/counter", to: 3 } },
      { kind: "media", out: 1, media: request(fillScene) },
    ]);

    // When
    const result = await run(document, ["--cache", cache]);

    // Then
    assert.equal(result.code, 1);
    assert.match(result.stderr, /graphics\/render: storyline\[0\]\.media: a request for "text\/counter" is not filled yet/);
  });

  test("leaves another tool's media request as written where every request has `duration`", async () => {
    // Given
    const other = { tool: "text/counter", to: 3 };
    const document = sequence([
      { kind: "media", media: other },
      { kind: "media", out: 1, media: request(fillScene, { duration: 1 }) },
    ]);

    // When
    const result = await filled(document);

    // Then
    assert.deepEqual(result.storyline[0].media, other);
    assert.equal(result.storyline[1].media.kind, "imageSequence");
  });
});

// Families installed nowhere: Impact's, renamed in place, the same length.
const PACK_FAMILY = "Gpfont";
const NARROW_FAMILY = "Gpnarw";
const IMPACT = "/System/Library/Fonts/Supplemental/Impact.ttf";
const HELVETICA_NEUE = "/System/Library/Fonts/HelveticaNeue.ttc";

// Writes to `to` the single-face font `from` with every `name` in its `name` table replaced by `renamed`, which is as
// long, so the table keeps its length and offsets, and where `width` is given, its OS/2 width class set to it.
async function renamedFont(from, to, name, renamed, width = undefined) {
  const bytes = await readFile(from);
  const tables = bytes.readUInt16BE(4);
  for (let index = 0; index < tables; index++) {
    const record = 12 + index * 16;
    const tag = bytes.toString("latin1", record, record + 4);
    const start = bytes.readUInt32BE(record + 8);
    if (tag === "OS/2" && width !== undefined) bytes.writeUInt16BE(width, start + 6);
    if (tag !== "name") continue;
    const table = bytes.subarray(start, start + bytes.readUInt32BE(record + 12));
    const pairs = [
      [Buffer.from(name, "latin1"), Buffer.from(renamed, "latin1")],
      [Buffer.from(name, "utf16le").swap16(), Buffer.from(renamed, "utf16le").swap16()],
    ];
    for (const [old, replacement] of pairs) {
      for (let at = table.indexOf(old); at >= 0; at = table.indexOf(old, at + old.length)) replacement.copy(table, at);
    }
  }
  await writeFile(to, bytes);
}

describe("the faces of the pack fonts a theme's font is set in", () => {
  let cache;
  let home;
  let folder;
  let facesScene;
  before(async () => {
    cache = await temporary();
    home = await temporary();
    folder = await temporary();
    facesScene = join(folder, "faces.js");
    await writeFile(facesScene, FACES_SCENE);
    // house, stamp and narrow carry the family their theme's font names, bare does not, and neue carries it in a
    // collection.
    const packs = [
      ["house", [PACK_FAMILY]],
      ["bare", [PACK_FAMILY]],
      ["stamp", [PACK_FAMILY]],
      ["narrow", [NARROW_FAMILY]],
      ["neue", ["Helvetica Neue"]],
    ];
    for (const [pack, font] of packs) {
      await mkdir(join(home, "packs", pack, "themes"), { recursive: true });
      await mkdir(join(home, "packs", pack, "fonts"));
      await writeFile(join(home, "packs", pack, "pack.json"), JSON.stringify({ engine: "^0.1", name: pack }));
      await writeFile(join(home, "packs", pack, "themes", `${pack}.json`), JSON.stringify({ font }));
    }
    await renamedFont(IMPACT, join(home, "packs", "house", "fonts", `${PACK_FAMILY}.ttf`), "Impact", PACK_FAMILY);
    await renamedFont(IMPACT, join(home, "packs", "stamp", "fonts", `${PACK_FAMILY}.ttf`), "Impact", PACK_FAMILY);
    await renamedFont(IMPACT, join(home, "packs", "narrow", "fonts", `${NARROW_FAMILY}.ttf`), "Impact", NARROW_FAMILY, 3);
    await copyFile(HELVETICA_NEUE, join(home, "packs", "neue", "fonts", "HelveticaNeue.ttc"));
  });
  after(async () => {
    await remove(cache);
    await remove(home);
    await remove(folder);
  });

  // Runs the tool on a document of one request under `theme` with the packs in `home`, and gives the request's media
  // and standard error.
  async function drawn(media, theme = undefined) {
    const document = sequence([{ kind: "media", media }], theme === undefined ? {} : { theme });
    const result = await run(document, ["--cache", cache], { FRAMES_HOME: home });
    assert.equal(result.code, 0, result.stderr);
    return { media: JSON.parse(result.stdout).storyline[0].media, stderr: result.stderr };
  }

  async function lastFrame(media) {
    const files = (await readdir(media.directory)).sort();
    return png(join(media.directory, files.at(-1)));
  }

  // The last frame of kinetic text set at `weight` in `font`, where given, under `theme`.
  async function kinetic(weight, theme, font = undefined) {
    const args = { lines: ["Rag Wq"], size: 60, weight, start: 0, exit: false, preset: "pop", ...(font ? { font } : {}) };
    const media = request("kinetic", { duration: 1.5, size: [240, 120], quality: { draft: true }, args });
    return lastFrame((await drawn(media, theme)).media);
  }

  function same(image, other) {
    return Buffer.from(image.data).equals(Buffer.from(other.data));
  }

  test("draws the theme's font in the face of a pack font installed nowhere, as the face it was made from draws", async () => {
    // Given: house's fonts/ holds Impact renamed, and bare holds no font

    // When
    const packed = await kinetic(400, "house/house");
    const fallback = await kinetic(400, "bare/bare");
    const original = await kinetic(400, undefined, "Impact");

    // Then
    assert.ok(!same(packed, fallback), "the pack font draws as the fallback font");
    assert.ok(same(packed, original), "the pack font draws otherwise than the face it was made from");
  });

  test("loads each face of a collection as the face frames sets the weight in", async () => {
    // Given: neue's fonts/ holds a copy of Helvetica Neue's collection, whose Medium and MediumItalic are both 500 and
    // upright

    // When
    const packed = await kinetic(500, "neue/neue");
    const installed = await kinetic(500, undefined, "Helvetica Neue");

    // Then
    assert.ok(same(packed, installed), "the collection's faces draw otherwise than the installed Helvetica Neue");
  });

  test("loads every face of the pack fonts of the theme's font, and none under the base theme", async () => {
    // Given
    const cases = [
      [undefined, 0],
      ["bare/bare", 0],
      ["house/house", 1],
      ["neue/neue", 14],
    ];

    for (const [theme, faces] of cases) {
      // When
      const { media } = await drawn(request(facesScene, { duration: 0.1, args: { faces } }), theme);

      // Then
      assert.deepEqual(pixel(await lastFrame(media), 4, 4), GREEN, `${theme ?? "the base theme"} loads other than ${faces} faces`);
    }
  });

  test("loads each face at the font-stretch of the width class frames reports for it", async () => {
    // Given: narrow's fonts/ holds Impact renamed, its OS/2 width class 3, condensed

    // When
    const { media } = await drawn(request(facesScene, { duration: 0.1, args: { faces: 1, stretch: "75%" } }), "narrow/narrow");

    // Then
    assert.deepEqual(pixel(await lastFrame(media), 4, 4), GREEN, "the face is not loaded at 75%");
  });

  test("draws again when a face file changes", async () => {
    // Given
    const media = request(facesScene, { duration: 0.1, args: { faces: 1 } });
    const first = await drawn(media, "stamp/stamp");
    const later = new Date(Date.now() + 60000);
    await utimes(join(home, "packs", "stamp", "fonts", `${PACK_FAMILY}.ttf`), later, later);

    // When
    const second = await drawn(media, "stamp/stamp");

    // Then
    assert.notEqual(second.media.directory, first.media.directory);
    assert.match(second.stderr, /frames drawn in/);
  });
});
