import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { covered, documentOf, draw, png, remove, run, temporary } from "./support.js";

// Each face of a box: its outward normal and two axes along it whose cross product is the normal.
const FACES = [
  [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
  [[-1, 0, 0], [0, 0, 1], [0, 1, 0]],
  [[0, 1, 0], [0, 0, 1], [1, 0, 0]],
  [[0, -1, 0], [1, 0, 0], [0, 0, 1]],
  [[0, 0, 1], [1, 0, 0], [0, 1, 0]],
  [[0, 0, -1], [0, 1, 0], [1, 0, 0]],
];

const COLOURS = {
  red: [1, 0, 0],
  green: [0, 1, 0],
  blue: [0, 0, 1],
  yellow: [1, 1, 0],
  cyan: [0, 1, 1],
  magenta: [1, 0, 1],
};

// A glTF document with its buffer embedded: each box a node at `centre` of `size`, its faces in the order of FACES
// coloured `faces` (one colour for all, or six), and `slide`, an animation moving one node's translation.
function gltf(boxes, slide = null) {
  const floats = [];
  const materials = [];
  const meshes = boxes.map(({ size, faces }) => {
    const primitives = FACES.map(([normal, u, v], index) => {
      const colour = Array.isArray(faces) ? faces[index] : faces;
      if (!materials.includes(colour)) materials.push(colour);
      const half = (axis) => axis.map((value, at) => (value * size[at]) / 2);
      const [n, a, b] = [half(normal), half(u), half(v)];
      const corners = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([i, j]) => n.map((value, at) => value + i * a[at] + j * b[at]));
      const offset = floats.length * 4;
      floats.push(...corners.flat(), ...corners.flatMap(() => normal));
      return { offset, corners, material: materials.indexOf(colour) };
    });
    return primitives;
  });
  const accessors = [];
  const accessor = (entry) => accessors.push(entry) - 1;
  const indices = accessor({ bufferView: 1, componentType: 5123, count: 6, type: "SCALAR" });
  const document = {
    asset: { version: "2.0" },
    scene: 0,
    scenes: [{ nodes: boxes.map((_, index) => index) }],
    nodes: boxes.map(({ centre }, index) => ({ mesh: index, translation: centre })),
    materials: materials.map((name) => ({
      pbrMetallicRoughness: { baseColorFactor: [...COLOURS[name], 1], metallicFactor: 0, roughnessFactor: 0.7 },
    })),
    meshes: meshes.map((primitives) => ({
      primitives: primitives.map(({ offset, corners, material }) => {
        const min = [0, 1, 2].map((at) => Math.min(...corners.map((corner) => corner[at])));
        const max = [0, 1, 2].map((at) => Math.max(...corners.map((corner) => corner[at])));
        const position = accessor({ bufferView: 0, byteOffset: offset, componentType: 5126, count: 4, type: "VEC3", min, max });
        const normal = accessor({ bufferView: 0, byteOffset: offset + 48, componentType: 5126, count: 4, type: "VEC3" });
        return { attributes: { POSITION: position, NORMAL: normal }, indices, material };
      }),
    })),
    accessors,
  };
  if (slide) {
    const times = floats.length * 4;
    floats.push(...slide.times);
    const values = floats.length * 4;
    floats.push(...slide.translations.flat());
    const input = accessor({ bufferView: 0, byteOffset: times, componentType: 5126, count: slide.times.length, type: "SCALAR", min: [slide.times[0]], max: [slide.times.at(-1)] });
    const output = accessor({ bufferView: 0, byteOffset: values, componentType: 5126, count: slide.times.length, type: "VEC3" });
    document.animations = [{ name: "slide", samplers: [{ input, output, interpolation: "LINEAR" }], channels: [{ sampler: 0, target: { node: slide.node, path: "translation" } }] }];
  }
  const vertices = Buffer.from(new Float32Array(floats).buffer);
  const order = Buffer.from(new Uint16Array([0, 1, 2, 0, 2, 3]).buffer);
  const data = Buffer.concat([vertices, order]);
  document.buffers = [{ byteLength: data.length, uri: `data:application/octet-stream;base64,${data.toString("base64")}` }];
  document.bufferViews = [
    { buffer: 0, byteOffset: 0, byteLength: vertices.length },
    { buffer: 0, byteOffset: vertices.length, byteLength: order.length },
  ];
  return document;
}

// The colour of COLOURS a pixel shows, by its channels relative to its brightest, or null.
function colourOf([r, g, b, a]) {
  const top = Math.max(r, g, b);
  if (a < 200 || top < 30) return null;
  const hue = [r / top, g / top, b / top].map((value) => (value > 0.6 ? 1 : value < 0.35 ? 0 : 0.5));
  return Object.keys(COLOURS).find((name) => COLOURS[name].every((value, at) => value === hue[at])) ?? null;
}

function census(image) {
  const counts = Object.fromEntries(Object.keys(COLOURS).map((name) => [name, 0]));
  for (let at = 0; at < image.data.length; at += 4) {
    const name = colourOf(image.data.subarray(at, at + 4));
    if (name) counts[name]++;
  }
  return counts;
}

// The pixels of `image` that `keep` takes, given [x, y, rgba]: their count, mean and bounds.
function region(image, keep) {
  const found = { count: 0, x: 0, y: 0, left: Infinity, right: -Infinity, top: Infinity, bottom: -Infinity };
  for (let y = 0; y < image.height; y++) {
    for (let x = 0; x < image.width; x++) {
      const at = (y * image.width + x) * 4;
      if (!keep(x, y, image.data.subarray(at, at + 4))) continue;
      found.count++;
      found.x += x;
      found.y += y;
      found.left = Math.min(found.left, x);
      found.right = Math.max(found.right, x);
      found.top = Math.min(found.top, y);
      found.bottom = Math.max(found.bottom, y);
    }
  }
  found.x /= found.count;
  found.y /= found.count;
  return found;
}

// Where the corners of a box `size` centred at the origin fall in a picture `w` by `h`, seen as the scene places
// it with `fit` and `tilt`: [left, top, right, bottom] in pixels.
function projected(size, w, h, fit, tilt) {
  const k = 1 / Math.max(size[1], 0.8 * size[0], 0.8 * size[2]);
  const radius = 0.5 * Math.hypot(...size) * k;
  const tangent = Math.tan((13 * Math.PI) / 180);
  const distance = Math.max(radius / (fit * tangent), radius / (fit * tangent * (w / h)));
  const angle = (tilt * Math.PI) / 180;
  const eye = [0, distance * Math.sin(angle), distance * Math.cos(angle)];
  const up = [0, Math.cos(angle), -Math.sin(angle)];
  const xs = [];
  const ys = [];
  for (const i of [-1, 1]) {
    for (const j of [-1, 1]) {
      for (const l of [-1, 1]) {
        const point = [(i * size[0] * k) / 2 - eye[0], (j * size[1] * k) / 2 - eye[1], (l * size[2] * k) / 2 - eye[2]];
        const depth = -(point[0] * eye[0] + point[1] * eye[1] + point[2] * eye[2]) / distance;
        const across = point[0];
        const rise = point[0] * up[0] + point[1] * up[1] + point[2] * up[2];
        xs.push(w / 2 + (across / depth / tangent) * (h / 2));
        ys.push(h / 2 - (rise / depth / tangent) * (h / 2));
      }
    }
  }
  return [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)];
}

async function digest(directory, file) {
  return createHash("sha256").update(await readFile(join(directory, file))).digest("hex");
}

describe("model", () => {
  const draft = { draft: true };
  let cache;
  let painted;
  let sliding;
  before(async () => {
    cache = await temporary();
    painted = join(cache, "painted.gltf");
    sliding = join(cache, "sliding.gltf");
    const faces = ["green", "yellow", "cyan", "magenta", "red", "blue"];
    await writeFile(painted, JSON.stringify(gltf([{ centre: [3, 2, -1], size: [1.5, 1, 1], faces }])));
    const marker = { centre: [0, 0.8, 0], size: [0.4, 0.4, 0.4], faces: "blue" };
    const slide = { node: 1, times: [0, 2], translations: [[-1, 0.8, 0.5], [1, 0.8, 0.5]] };
    await writeFile(sliding, JSON.stringify(gltf([{ centre: [0, 0, 0], size: [1, 1, 1], faces: "red" }, marker], slide)));
  });
  after(async () => {
    await remove(cache);
  });

  test("centres the model and fits its bounds to the frame from above", async () => {
    // Given: a box 1.5 wide, 1 high and 1 deep whose centre is away from the origin, seen from the front
    const format = { size: [160, 120], fps: 5 };
    const request = { scene: "model", duration: 0.2, quality: draft, args: { file: painted, move: "still", shadow: false } };

    // When
    const { directory, files } = await draw(request, cache, [], format);

    // Then: what it covers is where its corners fall, 0.72 of the frame reaching its bounding sphere, 12 degrees up
    const sut = region(await png(join(directory, files[0])), (x, y, [, , , a]) => a > 0);
    const [left, top, right, bottom] = projected([1.5, 1, 1], 160, 120, 0.72, 12);
    assert.ok(Math.abs(sut.left - left) <= 1.5, `left ${sut.left} is not ${left}`);
    assert.ok(Math.abs(sut.right + 1 - right) <= 1.5, `right ${sut.right + 1} is not ${right}`);
    assert.ok(Math.abs(sut.top - top) <= 1.5, `top ${sut.top} is not ${top}`);
    assert.ok(Math.abs(sut.bottom + 1 - bottom) <= 1.5, `bottom ${sut.bottom + 1} is not ${bottom}`);
  });

  test("a turntable turns 50 degrees a second from 20 degrees to the left", async () => {
    // Given: the right face green, the left yellow, the front red and the back blue
    const format = { size: [120, 120], fps: 5 };
    const request = { scene: "model", duration: 3.8, quality: draft, args: { file: painted, shadow: false } };

    // When
    const { directory, files } = await draw(request, cache, [], format);
    const at = async (frame) => census(await png(join(directory, files[frame])));
    // A face out of sight leaves at most the few edge pixels where two others blend into its colour.
    const hidden = (count) => count < 20;

    // Then: at 0 s the front and the right face show; at 0.4 s the front faces the camera alone, the sides edge on;
    // at 0.6 s the left face shows; at 3.6 s, half a turn on, the back and the left show and the front does not
    const start = await at(0);
    assert.ok(start.red > 100 && start.green > 20 && hidden(start.yellow) && hidden(start.blue), JSON.stringify(start));
    const front = await at(2);
    assert.ok(front.red > 100 && hidden(front.green) && hidden(front.yellow), JSON.stringify(front));
    const past = await at(3);
    assert.ok(past.yellow > 20 && hidden(past.green), JSON.stringify(past));
    const half = await at(18);
    assert.ok(half.blue > 100 && half.yellow > 20 && hidden(half.red) && hidden(half.green), JSON.stringify(half));
  });

  test("a pop starts from nothing", async () => {
    const request = { scene: "model", duration: 0.2, quality: draft, args: { file: painted, move: "pop" } };
    const { directory, files } = await draw(request, cache, [], { size: [120, 120], fps: 5 });
    assert.ok(covered(await png(join(directory, files[0]))) <= 1);
  });

  test("play sets the file's animation to the frame's time", async () => {
    // Given: a blue marker the clip slides from x -1 to x 1 over 2 s, in front of a red cube
    const format = { size: [120, 120], fps: 2 };
    const request = (play) => ({ scene: "model", duration: 2, quality: draft, args: { file: sliding, move: "still", shadow: false, play } });

    // When
    const named = await draw(request("slide"), cache, [], format);
    const numbered = await draw(request(0), cache, [], format);
    const resting = await draw(request(null), cache, [], format);

    // Then: the marker is left of the middle at 0 s, in the middle at 1 s and right of it at 1.5 s; at rest it stays
    // in the middle
    const marker = async ({ directory, files }, frame) => region(await png(join(directory, files[frame])), (x, y, rgba) => colourOf(rgba) === "blue").x;
    assert.ok((await marker(named, 0)) < 45);
    assert.ok(Math.abs((await marker(named, 2)) - 59.5) < 2);
    assert.ok((await marker(named, 3)) > 70);
    assert.ok(Math.abs((await marker(resting, 0)) - 59.5) < 2);
    assert.equal(await digest(numbered.directory, numbered.files[1]), await digest(named.directory, named.files[1]));
  });

  test("draws a soft shadow on the floor under the model", async () => {
    // Given
    const format = { size: [120, 120], fps: 5 };
    const request = (shadow) => ({ scene: "model", duration: 0.2, quality: draft, args: { file: sliding, move: "still", shadow } });

    // When
    const shaded = await draw(request(true), cache, [], format);
    const bare = await draw(request(false), cache, [], format);

    // Then: the pixels the shadow adds are black, at most 42% opaque, centred under the model and wider than it
    const plain = await png(join(bare.directory, bare.files[0]));
    const model = region(plain, (x, y, [, , , a]) => a > 0);
    const sut = region(await png(join(shaded.directory, shaded.files[0])), (x, y, [r, g, b, a]) => {
      if (a === 0 || plain.data[(y * plain.width + x) * 4 + 3] > 0) return false;
      assert.ok(Math.max(r, g, b) <= 2 && a <= 108, `pixel ${x}, ${y} is ${[r, g, b, a]}`);
      return true;
    });
    assert.ok(sut.count > 50);
    assert.ok(Math.abs(sut.x - 59.5) < 1.5);
    assert.ok(sut.bottom > model.bottom && sut.y > model.y);
    assert.ok(sut.left < model.left && sut.right > model.right);
  });

  test("draws the same bytes in any split of its frames", async () => {
    const request = { scene: "model", duration: 2.7, args: { file: sliding, play: "slide" } };
    const format = { size: [64, 64], fps: 30 };
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"], format);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"], format);
    for (let index = 0; index < whole.files.length; index++) {
      assert.equal(await digest(split.directory, split.files[index]), await digest(whole.directory, whole.files[index]), whole.files[index]);
    }
  });

  test("stops on a file that is not there", async () => {
    const result = await run(documentOf({ scene: "model", duration: 1, args: { file: "/nowhere/model.glb" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the scene "model" failed: file: no file is at \/nowhere\/model\.glb/);
  });

  test("stops on an animation the file does not have, naming those it has", async () => {
    const result = await run(documentOf({ scene: "model", duration: 1, args: { file: sliding, play: "spin" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the scene "model" failed: play: no animation is named "spin"\. The file's animations: "slide"/);
  });
});
