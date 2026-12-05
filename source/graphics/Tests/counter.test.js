import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { seeded } from "../../../packs/graphics/tools/render/page/common/random.js";
import {
  columnPosition,
  columnShown,
  counted,
  defaults,
  entrance,
  kind,
  landing,
  quality,
} from "../../../packs/graphics/tools/render/page/scenes/counter.js";
import { covered, documentOf, draw, png, remove, run, temporary } from "./support.js";

const FORMAT = { size: [960, 540], fps: 30 };

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

// The runs of picture columns that hold ink, left to right, each with the lowest row of its ink.
function inkRuns(image) {
  const runs = [];
  let current = null;
  for (let x = 0; x < image.width; x++) {
    let lowest = -1;
    for (let y = 0; y < image.height; y++) if (image.data[(y * image.width + x) * 4 + 3] > 128) lowest = y;
    if (lowest >= 0) {
      if (!current) runs.push((current = { left: x, right: x, bottom: lowest }));
      current.right = x;
      current.bottom = Math.max(current.bottom, lowest);
    } else {
      current = null;
    }
  }
  return runs;
}

describe("counter timing", () => {
  test("is a DOM scene drawn without supersampling or blur", () => {
    assert.equal(kind, "dom");
    assert.deepEqual(quality, { supersample: 1, blur: 1 });
  });

  test("counts from its start before it rolls and lands on its end after", () => {
    assert.equal(counted(0.2, defaults), 0);
    assert.equal(counted(1.8, defaults), 1234567);
    assert.equal(counted(2.5, defaults), 1234567);
    assert.ok(counted(1, defaults) > 0 && counted(1, defaults) < 1234567);
  });

  test("places each digit of the value in its column", () => {
    const sut = [0, 1, 2, 3, 4, 5, 6].map((place) => columnPosition(1234567, place));
    assert.deepEqual(sut, [7, 6, 5, 4, 3, 2, 1]);
  });

  test("rolls the millions column half a step only while every lower place rolls 9 to 0", () => {
    // When
    const sut = [0, 1, 2, 3, 4, 5, 6].map((place) => columnPosition(999999.5, place));

    // Then
    assert.deepEqual(sut, [9.5, 9.5, 9.5, 9.5, 9.5, 9.5, 0.5]);
  });

  test("moves a higher column only while all the places below it roll from 9 to 0", () => {
    // Given: values anywhere, and values in the last unit before a carry into each place
    const random = seeded(7);
    const values = [];
    for (let sample = 0; sample < 10000; sample++) {
      values.push(random() * 1234567);
      const carried = 10 ** (1 + Math.floor(random() * 6));
      values.push(Math.ceil((random() * 1234567) / carried) * carried - 1 + random());
    }

    // Then
    for (const scaled of values) {
      for (let place = 1; place <= 6; place++) {
        const position = columnPosition(scaled, place);
        if (Number.isInteger(position)) continue;
        for (let lower = 0; lower < place; lower++) {
          const below = columnPosition(scaled, lower);
          assert.ok(below > 9 && below < 10, `at ${scaled} place ${place} is at ${position} while place ${lower} is at ${below}`);
        }
      }
    }
  });

  test("shows only the ones column at 0 and a column for each digit of the value", () => {
    assert.deepEqual([0, 1, 2, 3].map((place) => columnShown(0, place, 0)), [true, false, false, false]);
    assert.deepEqual([5, 6, 7].map((place) => columnShown(1234567, place, 0)), [true, true, false]);
    assert.deepEqual([0, 1, 2, 3].map((place) => columnShown(0, place, 2)), [true, true, true, false]);
  });

  test("scales the box to 1.06 at its largest about 1.643 s, and to 1 before the landing", () => {
    // When
    let peak = { time: 0, scale: 0 };
    for (let time = 0; time <= 2.5; time += 0.0001) {
      const scale = landing(time, defaults.at, defaults.dur);
      if (scale > peak.scale) peak = { time, scale };
    }

    // Then
    assert.ok(Math.abs(peak.time - 1.6433) < 0.001, `peaks at ${peak.time}`);
    assert.ok(Math.abs(peak.scale - 1.06) < 1e-6, `peaks at ${peak.scale}`);
    assert.equal(landing(1.56, defaults.at, defaults.dur), 1);
  });

  test("comes in over the first 0.4 s", () => {
    assert.equal(entrance(0), 0);
    assert.equal(entrance(0.4), 1);
    assert.ok(entrance(0.2) > 0.9);
  });
});

describe("counter", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("draws nothing at 0, a single 0 at its start and 1,234,567 after it lands", async () => {
    // When
    const { directory, files } = await draw({ scene: "counter", duration: 2.2 }, cache, [], FORMAT);

    // Then
    assert.equal(files.length, 66);
    assert.equal(covered(await png(join(directory, files[0]))), 0);
    const start = inkRuns(await png(join(directory, files[6])));
    assert.equal(start.length, 1, "one glyph at t = 0.2");
    assert.ok(start[0].right - start[0].left < 0.7 * defaults.size);
    const end = inkRuns(await png(join(directory, files[65])));
    assert.equal(end.length, 9, "seven digits and two commas");
    const commas = [end[1], end[5]].map((comma) => comma.right - comma.left);
    const digits = end.filter((_, index) => index !== 1 && index !== 5).map((digit) => digit.right - digit.left);
    assert.ok(Math.max(...commas) < Math.min(...digits), "the second and sixth glyphs are the narrow commas");
  });

  test("sets the digits on the baseline of the prefix and the unit", async () => {
    // Given: a prefix, digits and unit whose glyphs all end on the baseline
    const request = { scene: "counter", duration: 2.2, args: { to: 111, prefix: "₩", unit: "K" } };

    // When
    const { directory, files } = await draw(request, cache, [], FORMAT);

    // Then
    const runs = inkRuns(await png(join(directory, files[65])));
    assert.ok(runs.length >= 5, "prefix, three ones and unit");
    const [prefix, digit] = runs;
    const unit = runs.at(-1);
    assert.ok(Math.abs(prefix.bottom - digit.bottom) <= 4, `the prefix ends at ${prefix.bottom}, the digits at ${digit.bottom}`);
    assert.ok(Math.abs(unit.bottom - digit.bottom) <= 4, `the unit ends at ${unit.bottom}, the digits at ${digit.bottom}`);
  });

  test("keeps the spaces at the edges of the prefix and the unit", async () => {
    // Given
    const tight = { scene: "counter", duration: 2.2, args: { to: 1, prefix: "$", unit: "K" } };
    const spaced = { scene: "counter", duration: 2.2, args: { to: 1, prefix: "$ ", unit: " K" } };

    // When
    const gaps = async (request) => {
      const { directory, files } = await draw(request, cache, [], FORMAT);
      const [prefix, digit, unit] = inkRuns(await png(join(directory, files[65])));
      return [digit.left - prefix.right, unit.left - digit.right];
    };
    const [tightGaps, spacedGaps] = [await gaps(tight), await gaps(spaced)];

    // Then: each space widens its gap by about the width of a space
    assert.ok(spacedGaps[0] - tightGaps[0] > 0.1 * defaults.size, `prefix gap ${tightGaps[0]} → ${spacedGaps[0]}`);
    assert.ok(spacedGaps[1] - tightGaps[1] > 0.05 * defaults.size, `unit gap ${tightGaps[1]} → ${spacedGaps[1]}`);
  });

  test("draws the same bytes on one page and split over four", async () => {
    // Given
    const request = { scene: "counter", duration: 2.2 };

    // When
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"], FORMAT);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"], FORMAT);

    // Then
    assert.deepEqual(await digests(split), await digests(whole));
  });

  test("stops on an alignment it does not know, naming the argument", async () => {
    const result = await run(documentOf({ scene: "counter", duration: 1, args: { align: "middle" } }, FORMAT), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /align: expected one of left, center, right/);
  });

  test("stops on a curve it does not know, naming the argument", async () => {
    const result = await run(documentOf({ scene: "counter", duration: 1, args: { ease: "wobble" } }, FORMAT), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /ease: no curve is named "wobble"/);
  });
});
