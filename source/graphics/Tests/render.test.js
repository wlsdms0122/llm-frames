import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { covered, documentOf, draw, pixel, png, remove, run, temporary } from "./support.js";

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

describe("render", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("draws a frame for each 1/fps of the duration into an image sequence", async () => {
    // When
    const result = await run(documentOf({ scene: "sweep", duration: 0.5 }), ["--cache", cache]);

    // Then
    assert.equal(result.code, 0, result.stderr);
    const media = JSON.parse(result.stdout).storyline[0].media;
    assert.equal(media.kind, "imageSequence");
    assert.equal(media.fps, 30);
    const { files } = await draw({ scene: "sweep", duration: 0.5 }, cache);
    assert.equal(files.length, 15);
    const image = await png(join(media.directory, files[0]));
    assert.deepEqual([image.width, image.height, image.channels], [320, 180, 4]);
  });

  test("draws the same bytes twice, and in any split of its frames", async () => {
    // Given
    const request = { scene: "sweep", duration: 1.4, args: { kind: "bars" } };

    // When
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"]);
    const again = await draw(request, join(cache, "again"), ["--pages", "1"]);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"]);

    // Then
    const expected = await digests(whole);
    assert.deepEqual(await digests(again), expected);
    assert.deepEqual(await digests(split), expected);
  });

  test("finds a drawn request in the cache instead of drawing it again", async () => {
    // Given
    const request = { scene: "sweep", duration: 0.3 };
    await draw(request, cache);

    // When
    const sut = await draw(request, cache);

    // Then
    assert.match(sut.stderr, /found in/);
  });

  test("averages premultiplied samples, so a soft edge over white has no dark fringe", async () => {
    // Given: a white wipe moving under motion blur over a transparent picture
    const request = { scene: "sweep", duration: 1, args: { colors: ["#FFFFFF"], kind: "stripes" }, quality: { blur: 8 } };

    // When
    const { directory, files } = await draw(request, cache);

    // Then: every pixel, composited over white, stays white
    for (const file of files) {
      const image = await png(join(directory, file));
      for (let at = 0; at < image.data.length; at += 4) {
        const alpha = image.data[at + 3] / 255;
        const over = image.data[at] * alpha + 255 * (1 - alpha);
        assert.ok(over > 253, `${file}: a pixel over white is ${over}`);
      }
    }
  });

  test("leaves a request for another tool as written", async () => {
    // Given
    const document = { kind: "sequence", format: { size: [320, 180], fps: 30 }, storyline: [{ kind: "media", media: { tool: "text/counter", to: 3 } }] };

    // When
    const result = await run(document, ["--cache", cache]);

    // Then
    assert.equal(result.code, 0, result.stderr);
    assert.deepEqual(JSON.parse(result.stdout), document);
  });

  test("stops on an unknown scene, naming the scenes", async () => {
    const result = await run(documentOf({ scene: "sweeep", duration: 1 }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /graphics\/render: storyline\[0\]\.media\.scene: unknown scene "sweeep"\. The scenes are .*sweep/);
  });

  test("stops on an argument the scene does not take", async () => {
    const result = await run(documentOf({ scene: "sweep", duration: 1, args: { colour: "#fff" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /storyline\[0\]\.media\.args: unknown key "colour"/);
  });

  test("stops on a quality out of range", async () => {
    const result = await run(documentOf({ scene: "sweep", duration: 1, quality: { blur: 0 } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /quality\.blur: expected a whole number from 1 to 32/);
  });

  test("stops on a request without a size where its sequence gives none", async () => {
    const result = await run(documentOf({ scene: "sweep", duration: 1 }, { fps: 30 }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the picture's size is the request's "size"/);
  });

  test("sweep covers every pixel with its last colour at the middle and nothing at its ends", async () => {
    // When
    const { directory, files } = await draw({ scene: "sweep", duration: 1, quality: { blur: 1 } }, cache);

    // Then
    const first = await png(join(directory, files[0]));
    const middle = await png(join(directory, files[15]));
    const last = await png(join(directory, files[29]));
    assert.equal(covered(first), 0);
    assert.equal(covered(last), 0);
    for (let y = 0; y < middle.height; y++) {
      for (let x = 0; x < middle.width; x++) assert.deepEqual(pixel(middle, x, y), [0x19, 0x1f, 0x28, 255]);
    }
  });
});
