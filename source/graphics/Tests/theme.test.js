import assert from "node:assert/strict";
import { mkdir, readdir, writeFile } from "node:fs/promises";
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
