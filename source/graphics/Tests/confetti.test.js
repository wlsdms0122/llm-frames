import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { covered, documentOf, draw, png, remove, run, temporary } from "./support.js";

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

async function alphas(directory, file) {
  const image = await png(join(directory, file));
  return image.data.filter((_, at) => at % 4 === 3);
}

// The alpha most pixels between transparent and opaque have: the inside of a piece drawn at less than full opacity.
function commonAlpha(values) {
  const counts = new Array(256).fill(0);
  for (const value of values) counts[value]++;
  counts[0] = 0;
  counts[255] = 0;
  return counts.indexOf(Math.max(...counts));
}

describe("confetti", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("burst draws nothing before its start at 0.1 s", async () => {
    // When
    const blurred = await draw({ scene: "confetti", duration: 1 }, cache);
    const sharp = await draw({ scene: "confetti", duration: 1, quality: { draft: true } }, cache);

    // Then: frames 0 to 2 are before 0.1 s, and frame 3 is at it
    for (const file of blurred.files.slice(0, 3)) assert.equal(covered(await png(join(blurred.directory, file))), 0, file);
    for (const file of sharp.files.slice(0, 4)) assert.equal(covered(await png(join(sharp.directory, file))), 0, file);
    assert.ok(covered(await png(join(sharp.directory, sharp.files[6]))) > 0);
  });

  test("a piece comes in over its first 0.08 s", async () => {
    // When: one large piece, which starts from 0.1 s to 0.14 s
    const { directory, files } = await draw({ scene: "confetti", duration: 1, args: { count: 1, size: 60 }, quality: { draft: true } }, cache);

    // Then
    let opaque = false;
    for (const [frame, file] of files.entries()) {
      const most = Math.max(...(await alphas(directory, file)));
      const time = frame / 30;
      assert.ok(most <= 255 * Math.min(1, Math.max(0, (time - 0.1) / 0.08)) + 1, `frame ${frame}: alpha ${most}`);
      if (most === 255) opaque = true;
    }
    assert.ok(opaque, "the piece never reaches full opacity");
  });

  test("burst fades out over its last 0.4 s, to nothing at its end", async () => {
    // When
    const { directory, files } = await draw({ scene: "confetti", duration: 1.5, quality: { draft: true } }, cache);

    // Then: the last frames are 1, 2 and 3 frames before the end, at 1/12, 2/12 and 3/12 of full opacity
    for (const before of [1, 2, 3]) {
      const values = await alphas(directory, files[files.length - before]);
      const expected = (255 * before) / 12;
      assert.ok(Math.abs(commonAlpha(values) - expected) <= 1, `${before} before the end: alpha ${commonAlpha(values)}, not ${expected}`);
      assert.ok(Math.max(...values) < 255, `${before} before the end: a pixel is opaque`);
    }
  });

  test("draws the same bytes in one page and split over four", async () => {
    // Given
    const request = { scene: "confetti", duration: 1.5 };

    // When
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"]);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"]);

    // Then
    assert.deepEqual(await digests(split), await digests(whole));
  });

  test("stops on an unknown mode, naming the modes", async () => {
    const result = await run(documentOf({ scene: "confetti", duration: 1, args: { mode: "fountain" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /mode: expected one of burst, cannons, rain, found "fountain"/);
  });
});
