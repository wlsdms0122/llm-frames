import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import {
  barPath,
  barProgress,
  defaults,
  fontSize,
  kind,
  lineProgress,
  plotArea,
  quality,
} from "../../../packs/graphics/tools/render/page/scenes/chart.js";
import { documentOf, draw, pixel, png, remove, run, temporary } from "./support.js";

const FORMAT = { size: [960, 540], fps: 30 };
const BLUE = [0x31, 0x82, 0xf6];
const COUNT = defaults.data.length;

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

function near(colour, expected, tolerance = 8) {
  return colour[3] > 240 && expected.every((channel, index) => Math.abs(colour[index] - channel) <= tolerance);
}

// The runs of blue pixels along row `y`: [left, right] each.
function blueRuns(image, y) {
  const runs = [];
  let current = null;
  for (let x = 0; x < image.width; x++) {
    if (near(pixel(image, x, y), BLUE)) {
      if (!current) runs.push((current = [x, x]));
      current[1] = x;
    } else {
      current = null;
    }
  }
  return runs;
}

// The highest blue row in column `x`, or null.
function blueTop(image, x) {
  for (let y = 0; y < image.height; y++) if (near(pixel(image, x, y), BLUE)) return y;
  return null;
}

// The lowest row with ink between rows `from` and `to` in the columns `left` to `right`, or null.
function inkBottom(image, left, right, from, to) {
  for (let y = to; y >= from; y--) {
    for (let x = left; x <= right; x++) if (pixel(image, x, y)[3] > 128) return y;
  }
  return null;
}

describe("chart timing", () => {
  test("is a DOM scene drawn without supersampling or blur", () => {
    assert.equal(kind, "dom");
    assert.deepEqual(quality, { supersample: 1, blur: 1 });
  });

  test("starts the first bar at 0.2 s and grows the last one fully at about 1.355 s", () => {
    // Given
    const { at, dur } = defaults;
    const full = at + (dur * (5 * 0.55 + 2.2)) / 6;

    // Then
    assert.equal(barProgress(at, 0, COUNT, at, dur), 0);
    assert.ok(Math.abs(full - 1.355) < 0.001);
    assert.equal(barProgress(full, COUNT - 1, COUNT, at, dur), 1);
    assert.ok(barProgress(full - 0.01, COUNT - 1, COUNT, at, dur) < 1);
  });

  test("starts each bar after the one before it, while that one is still growing", () => {
    const { at, dur } = defaults;
    for (let index = 1; index < COUNT; index++) {
      const start = at + (index * dur * 0.55) / COUNT;
      assert.ok(barProgress(start, index, COUNT, at, dur) < 1e-9);
      assert.ok(barProgress(start + 0.01, index, COUNT, at, dur) > 0);
      const before = barProgress(start, index - 1, COUNT, at, dur);
      assert.ok(before > 0.5 && before < 1, `bar ${index - 1} is at ${before} when bar ${index} starts`);
    }
  });

  test("draws the line over its duration on an inOut curve", () => {
    assert.equal(lineProgress(0.2, 0.2, 1.4), 0);
    assert.equal(lineProgress(0.9, 0.2, 1.4), 0.5);
    assert.equal(lineProgress(1.6, 0.2, 1.4), 1);
  });

  test("lays the plot out inside the padding, room above for values and below for labels", () => {
    assert.ok(Math.abs(fontSize(1920, 1080) - 36.72) < 1e-9);
    assert.equal(fontSize(640, 360), 22);
    assert.deepEqual(plotArea({ w: 960, h: 540, pad: 80, values: false, labels: false }), { top: 80, bottom: 460, left: 80, right: 880 });
    const sut = plotArea({ w: 960, h: 540, pad: 80, values: true, labels: true });
    assert.ok(Math.abs(sut.top - (80 + 1.6 * 22)) < 1e-9 && Math.abs(sut.bottom - (460 - 1.9 * 22)) < 1e-9);
  });

  test("rounds only the two upper corners of a bar", () => {
    assert.equal(barPath(10, 20, 30, 100, 5), "M10,100V25Q10,20 15,20H35Q40,20 40,25V100Z");
  });
});

describe("chart", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("grows bars from nothing to their values, each value label riding on its bar's top", async () => {
    // Given
    const size = fontSize(...FORMAT.size);
    const { bottom, top } = plotArea({ w: 960, h: 540, pad: defaults.pad, values: true, labels: true });
    const largest = Math.max(...defaults.data);
    const heightOf = (value) => ((bottom - top) * value) / (largest * 1.15);

    // When
    const { directory, files } = await draw({ scene: "chart", duration: 2 }, cache, [], FORMAT);

    // Then: nothing blue at the start
    assert.equal(files.length, 60);
    const start = await png(join(directory, files[6]));
    assert.equal(blueRuns(start, Math.round(bottom) - 6).length, 0);

    // Then: at the end, six bars as tall as their values
    const end = await png(join(directory, files[59]));
    const bars = blueRuns(end, Math.round(bottom) - 6);
    assert.equal(bars.length, COUNT);
    bars.forEach(([left, right], index) => {
      const height = bottom - blueTop(end, Math.round((left + right) / 2));
      assert.ok(Math.abs(height - heightOf(defaults.data[index])) <= 2, `bar ${index} is ${height} tall`);
    });

    // Then: while they grow, each label's baseline is 0.55 fs above its bar's top
    for (const frame of [12, 18, 24]) {
      const image = await png(join(directory, files[frame]));
      for (const [index, [left, right]] of bars.entries()) {
        const barTop = blueTop(image, Math.round((left + right) / 2));
        if (barTop === null || bottom - barTop < 0.4 * heightOf(defaults.data[index])) continue;
        const labelBottom = inkBottom(image, left, right, 0, barTop - 2);
        assert.ok(labelBottom !== null, `frame ${frame}: no label above the bar at ${left}`);
        assert.ok(Math.abs(barTop - 0.55 * size - labelBottom) <= 3, `frame ${frame}: the label ends at ${labelBottom}, the bar at ${barTop}`);
      }
    }
  });

  test("draws the line from nothing, with every dot grown once it is drawn", async () => {
    // Given
    const { bottom, top, left, right } = plotArea({ w: 960, h: 540, pad: defaults.pad, values: true, labels: true });
    const largest = Math.max(...defaults.data);
    const dots = defaults.data.map((value, index) => [
      Math.round(left + 30 + ((right - left - 60) * index) / (COUNT - 1)),
      Math.round(bottom - ((bottom - top) * value) / (largest * 1.15)),
    ]);

    // When
    const { directory, files } = await draw({ scene: "chart", duration: 2, args: { type: "line" } }, cache, [], FORMAT);

    // Then
    const start = await png(join(directory, files[6]));
    for (const [x, y] of dots) assert.equal(pixel(start, x, y)[3], 0);
    const end = await png(join(directory, files[59]));
    for (const [x, y] of dots) {
      assert.deepEqual(pixel(end, x, y), [255, 255, 255, 255], `the dot at ${x}, ${y} is not filled white`);
      assert.ok(near(pixel(end, x + 10, y), BLUE, 24), `the dot at ${x}, ${y} has no blue ring`);
    }
  });

  test("draws the same bytes on one page and split over four", async () => {
    for (const type of ["bar", "line"]) {
      // Given
      const request = { scene: "chart", duration: 2, args: { type } };

      // When
      const whole = await draw(request, join(cache, `${type}-whole`), ["--pages", "1"], FORMAT);
      const split = await draw(request, join(cache, `${type}-split`), ["--pages", "4"], FORMAT);

      // Then
      assert.deepEqual(await digests(split), await digests(whole), type);
    }
  });

  test("stops on a type it does not know, naming the argument", async () => {
    const result = await run(documentOf({ scene: "chart", duration: 1, args: { type: "pie" } }, FORMAT), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /type: expected one of bar, line/);
  });
});
