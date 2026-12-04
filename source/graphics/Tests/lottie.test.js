import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile, readdir } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { covered, documentOf, draw, png, remove, run, temporary } from "./support.js";

// lottie-web's own test animations, installed by build.sh. lights: 800 x 600, transparent, fr 60, ip 0, op 300.
// adrock: 690 x 913, opaque.
const ANIMATIONS = join(import.meta.dirname, "../node_modules/lottie-web/test/animations");
const LIGHTS = join(ANIMATIONS, "lights.json");
const ADROCK = join(ANIMATIONS, "adrock.json");

const format = { size: [240, 135], fps: 30 };
const DRAFT = { draft: true };

async function digest(file) {
  return createHash("sha256").update(await readFile(file)).digest("hex");
}

// Draws each request as a clip of one document and gives, for each, the paths of its frames.
async function drawEach(requests, cache) {
  const document = documentOf({}, format);
  document.storyline = requests.map((request) => ({ kind: "media", media: { tool: "graphics/render", scene: "lottie", quality: DRAFT, ...request } }));
  const result = await run(document, ["--cache", cache]);
  if (result.code !== 0) throw new Error(result.stderr);
  return Promise.all(
    JSON.parse(result.stdout).storyline.map(async ({ media }) => (await readdir(media.directory)).sort().map((file) => join(media.directory, file))),
  );
}

describe("lottie", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("draws the Lottie frame from + t * fr * speed, between whole frames too", async () => {
    // When: at t = 0.5 with speed 0.25 the frame is 0 + 0.5 * 60 * 0.25 = 7.5
    const [played, at, whole, next] = await drawEach(
      [
        { duration: 1, args: { file: LIGHTS, speed: 0.25 } },
        { duration: 0.1, args: { file: LIGHTS, from: 7.5 } },
        { duration: 0.1, args: { file: LIGHTS, from: 7, speed: 0 } },
        { duration: 0.1, args: { file: LIGHTS, from: 8, speed: 0 } },
      ],
      cache,
    );

    // Then
    assert.equal(await digest(played[15]), await digest(at[0]));
    assert.notEqual(await digest(played[15]), await digest(played[0]));
    assert.notEqual(await digest(at[0]), await digest(whole[0]));
    assert.notEqual(await digest(at[0]), await digest(next[0]));
  });

  test("with loop wraps round [ip, op), without it holds at op - 1", async () => {
    // When: from 290, at t = 0.5 the frame is 320, which is 20 round a loop of 300 frames
    const [looped, wrapped, held, last] = await drawEach(
      [
        { duration: 1, args: { file: LIGHTS, from: 290, loop: true } },
        { duration: 0.1, args: { file: LIGHTS, from: 20 } },
        { duration: 1, args: { file: LIGHTS, from: 290 } },
        { duration: 0.1, args: { file: LIGHTS, from: 299 } },
      ],
      cache,
    );

    // Then
    assert.equal(await digest(looped[15]), await digest(wrapped[0]));
    assert.equal(await digest(held[15]), await digest(last[0]));
    assert.equal(await digest(held[25]), await digest(last[0]));
    assert.notEqual(await digest(looped[15]), await digest(held[15]));
  });

  test("cover fills the picture and contain leaves bars beside a tall animation", async () => {
    // When
    const [contain, cover] = await drawEach(
      [
        { duration: 0.1, args: { file: ADROCK } },
        { duration: 0.1, args: { file: ADROCK, fit: "cover" } },
      ],
      cache,
    );

    // Then: contained, 690 x 913 is 102 px wide in 135 px of height, centred
    const contained = await png(contain[0]);
    const columns = (image, from, to) => {
      let count = 0;
      for (let y = 0; y < image.height; y++) for (let x = from; x < to; x++) if (image.data[(y * image.width + x) * 4 + 3] > 0) count++;
      return count;
    };
    assert.equal(columns(contained, 0, 67), 0);
    assert.equal(columns(contained, 173, 240), 0);
    assert.equal(columns(contained, 72, 168), 96 * 135);
    const covering = await png(cover[0]);
    assert.equal(covered(covering, 254), 240 * 135);
  });

  test("tint turns every visible pixel its colour and keeps the alpha", async () => {
    // When
    const [plain, tinted] = await drawEach(
      [
        { duration: 0.1, args: { file: LIGHTS, from: 120 } },
        { duration: 0.1, args: { file: LIGHTS, from: 120, tint: "#ff3366" } },
      ],
      cache,
    );

    // Then
    const before = await png(plain[0]);
    const sut = await png(tinted[0]);
    let visible = 0;
    for (let at = 0; at < sut.data.length; at += 4) {
      const alpha = sut.data[at + 3];
      assert.equal(alpha, before.data[at + 3]);
      if (alpha < 64) continue;
      visible++;
      const error = Math.max(Math.abs(sut.data[at] - 255), Math.abs(sut.data[at + 1] - 0x33), Math.abs(sut.data[at + 2] - 0x66));
      assert.ok(error <= (alpha === 255 ? 0 : 3), `${Array.from(sut.data.subarray(at, at + 4))}`);
    }
    assert.ok(visible > 100, `${visible}`);
  });

  test("draws the same bytes in any split of its frames", async () => {
    const request = { scene: "lottie", duration: 0.6, args: { file: LIGHTS, from: 280, speed: 1.3, loop: true } };
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"], format);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"], format);
    for (let index = 0; index < whole.files.length; index++) {
      assert.equal(await digest(join(split.directory, split.files[index])), await digest(join(whole.directory, whole.files[index])), whole.files[index]);
    }
  });

  test("stops on a file that is not there", async () => {
    const result = await run(documentOf({ scene: "lottie", duration: 1, args: { file: "/nowhere/lights.json" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the scene "lottie" failed: file: expected the absolute path of an existing Lottie JSON file, found "\/nowhere\/lights.json"/);
  });

  test("stops on a fit it does not know", async () => {
    const result = await run(documentOf({ scene: "lottie", duration: 1, args: { file: LIGHTS, fit: "fill" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /fit: expected one of contain, cover, found "fill"/);
  });
});
