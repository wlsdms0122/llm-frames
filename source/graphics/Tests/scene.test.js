import assert from "node:assert/strict";
import { mkdir, symlink, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { documentOf, draw, pixel, png, remove, run, temporary } from "./support.js";

const FORMAT = { size: [320, 180], fps: 10 };

// A canvas scene that fills the picture with `color`, passed through the `paint` of the module beside it.
const CANVAS_SCENE = `import { ease } from "graphics/ease.js";
import { paint } from "./paint.js";

export const kind = "canvas";
export const quality = { supersample: 1, blur: 1 };
export const defaults = { color: "#000000" };

export default async function fill({ canvas, args }) {
  const context = canvas.getContext("2d");
  const { color } = { ...defaults, ...args };
  return (time) => {
    context.clearRect(0, 0, canvas.width, canvas.height);
    context.globalAlpha = ease("linear", 1);
    context.fillStyle = paint(color);
    context.fillRect(0, 0, canvas.width, canvas.height);
  };
}
`;

// A DOM scene whose bar grows from no width to the whole picture over a second, by a CSS animation.
const DOM_SCENE = `export const kind = "dom";
export const quality = { supersample: 1, blur: 1 };
export const defaults = { color: "#000000" };

export default async function grow({ root, args }) {
  const style = document.createElement("style");
  style.textContent = "@keyframes grow { from { width: 0%; } to { width: 100%; } }";
  document.head.appendChild(style);
  const bar = document.createElement("div");
  Object.assign(bar.style, { position: "absolute", left: "0", top: "0", height: "100%", background: args.color, animation: "grow 1s linear both" });
  root.appendChild(bar);
  return () => {};
}
`;

describe("a scene module of the user's", () => {
  let cache;
  let folder;
  before(async () => {
    cache = await temporary();
    folder = await temporary();
  });
  after(async () => {
    await remove(cache);
    await remove(folder);
  });

  // Writes `files`, file names to their text, into a new directory of `folder` and gives the directory.
  async function scene(name, files) {
    const directory = join(folder, name);
    await mkdir(directory, { recursive: true });
    for (const [file, text] of Object.entries(files)) await writeFile(join(directory, file), text);
    return directory;
  }

  test("draws a canvas scene by its path, with a shared helper and a module beside it", async () => {
    // Given
    const directory = await scene("canvas", { "fill.js": CANVAS_SCENE, "paint.js": "export const paint = (color) => color;\n" });

    // When
    const { directory: frames, files } = await draw({ scene: join(directory, "fill.js"), duration: 0.3, args: { color: "#FF8800" } }, cache, [], FORMAT);

    // Then
    assert.equal(files.length, 3);
    const image = await png(join(frames, files[0]));
    assert.deepEqual(pixel(image, 160, 90), [0xff, 0x88, 0x00, 255]);
  });

  test("draws again when a file beside the scene module changes", async () => {
    // Given
    const directory = await scene("changed", { "fill.js": CANVAS_SCENE, "paint.js": "export const paint = (color) => color;\n" });
    const request = { scene: join(directory, "fill.js"), duration: 0.1, args: { color: "#FF8800" } };
    const first = await draw(request, cache, [], FORMAT);
    await writeFile(join(directory, "paint.js"), 'export const paint = () => "#0044FF";\n');

    // When
    const sut = await draw(request, cache, [], FORMAT);

    // Then
    assert.notEqual(sut.directory, first.directory);
    assert.doesNotMatch(sut.stderr, /found in/);
    const image = await png(join(sut.directory, sut.files[0]));
    assert.deepEqual(pixel(image, 160, 90), [0x00, 0x44, 0xff, 255]);
  });

  test("draws again when a file a symbolic link beside the scene module points to changes", async () => {
    // Given
    const directory = await scene("linked", { "fill.js": CANVAS_SCENE });
    const shared = await scene("shared", { "paint.js": "export const paint = (color) => color;\n" });
    await symlink(join(shared, "paint.js"), join(directory, "paint.js"));
    const request = { scene: join(directory, "fill.js"), duration: 0.1, args: { color: "#FF8800" } };
    const first = await draw(request, cache, [], FORMAT);
    await writeFile(join(shared, "paint.js"), 'export const paint = () => "#0044FF";\n');

    // When
    const sut = await draw(request, cache, [], FORMAT);

    // Then
    assert.notEqual(sut.directory, first.directory);
    const image = await png(join(sut.directory, sut.files[0]));
    assert.deepEqual(pixel(image, 160, 90), [0x00, 0x44, 0xff, 255]);
  });

  test("draws a DOM scene by its path, its CSS animation on the frame's time", async () => {
    // Given
    const directory = await scene("dom", { "grow.js": DOM_SCENE });

    // When
    const { directory: frames, files } = await draw({ scene: join(directory, "grow.js"), duration: 1, args: { color: "#22AA44" } }, cache, [], FORMAT);

    // Then: at 0.5 s the bar covers the left half
    const image = await png(join(frames, files[5]));
    assert.deepEqual(pixel(image, 80, 90), [0x22, 0xaa, 0x44, 255]);
    assert.equal(pixel(image, 240, 90)[3], 0);
  });

  test("stops on a path where no file is", async () => {
    const result = await run(documentOf({ scene: join(folder, "missing.js"), duration: 1 }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /graphics\/render: storyline\[0\]\.media\.scene: no file is at .*missing\.js/);
  });

  test("stops on a scene module in a folder of more than 4000 files", async () => {
    // Given
    const directory = await scene("crowded", { "fill.js": CANVAS_SCENE, "paint.js": "export const paint = (color) => color;\n" });
    await mkdir(join(directory, "deep", "er"), { recursive: true });
    await Promise.all(Array.from({ length: 4000 }, (_, index) => writeFile(join(directory, "deep", "er", `${index}.txt`), "")));

    // When
    const result = await run(documentOf({ scene: join(directory, "fill.js"), duration: 1 }), ["--cache", cache]);

    // Then
    assert.equal(result.code, 1);
    assert.match(result.stderr, /storyline\[0\]\.media\.scene: the folder .*crowded holds more than 4000 files/);
  });

  test("stops on a path that is not a .js file", async () => {
    // Given
    const directory = await scene("text", { "fill.txt": CANVAS_SCENE });

    // When
    const result = await run(documentOf({ scene: join(directory, "fill.txt"), duration: 1 }), ["--cache", cache]);

    // Then
    assert.equal(result.code, 1);
    assert.match(result.stderr, /storyline\[0\]\.media\.scene: .*fill\.txt is not a scene module, a \.js file/);
  });

  test("stops on a scene module of another kind, naming the export", async () => {
    // Given
    const directory = await scene("kind", { "fill.js": CANVAS_SCENE.replace('"canvas"', '"svg"'), "paint.js": "export const paint = (color) => color;\n" });

    // When
    const result = await run(documentOf({ scene: join(directory, "fill.js"), duration: 1 }), ["--cache", cache]);

    // Then
    assert.equal(result.code, 1);
    assert.match(result.stderr, /storyline\[0\]\.media\.scene: .*fill\.js: kind: expected "canvas" or "dom", found "svg"/);
  });
});
