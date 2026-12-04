import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import {
  barPath,
  barProgress,
  defaults,
  donutPieces,
  reaches,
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
const MUTED = [0xd1, 0xd6, 0xdb];
const TRACK = [0xe5, 0xe8, 0xeb];
// A ring without a legend in FORMAT is centred, its outer radius half of 540 less the padding twice.
const RING = { cx: 480, cy: 270, outer: (540 - 2 * defaults.pad) / 2 };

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

// The pixel on the middle of the ring's band at `share` of the turn clockwise from 12 o'clock.
function onRing(image, share, thickness = defaults.thickness) {
  const middle = RING.outer * (1 - thickness / 2);
  const angle = 2 * Math.PI * share;
  return pixel(image, Math.round(RING.cx + middle * Math.sin(angle)), Math.round(RING.cy - middle * Math.cos(angle)));
}

// `from` mixed toward `to` by `share`.
function mix(from, to, share) {
  return from.map((value, index) => value + (to[index] - value) * share);
}

// The pixels with ink in the rows `top` to `bottom` and the columns `left` to `right`.
function ink(image, left, top, right, bottom) {
  let count = 0;
  for (let y = top; y <= bottom; y++) for (let x = left; x <= right; x++) if (pixel(image, x, y)[3] > 128) count++;
  return count;
}

// The highest alpha in the rows `top` to `bottom` and the columns `left` to `right`.
function opaqueness(image, left, top, right, bottom) {
  let highest = 0;
  for (let y = top; y <= bottom; y++) for (let x = left; x <= right; x++) highest = Math.max(highest, pixel(image, x, y)[3]);
  return highest;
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

  test("cuts a donut's turn into its values in order, the rest of max the track", () => {
    assert.deepEqual(donutPieces([72], 100), { segments: [[0, 0.72]], track: [0.72, 1] });
    assert.deepEqual(donutPieces([1, 1, 2], 4), { segments: [[0, 0.25], [0.25, 0.5], [0.5, 1]], track: null });
  });

  test("takes values written to add up to max as filling the turn, whatever the rounding of their sum", () => {
    assert.ok(reaches(0.1 + 0.2, 0.3));
    assert.equal(donutPieces([0.1, 0.2], 0.3).track, null);
    assert.ok(!reaches(99.99, 100));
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

  test("colours a bar by its data entry's color", async () => {
    // Given
    const { bottom } = plotArea({ w: 960, h: 540, pad: defaults.pad, values: true, labels: true });
    const data = defaults.data.map((value, index) => (index === 0 ? { label: "1", value, color: "#e02020" } : value));

    // When
    const { directory, files } = await draw({ scene: "chart", duration: 2, args: { data } }, cache, [], FORMAT);

    // Then: the first bar red, the other five blue
    const end = await png(join(directory, files[59]));
    const row = Math.round(bottom) - 6;
    const [first] = blueRuns(end, row);
    assert.equal(blueRuns(end, row).length, COUNT - 1);
    let red = 0;
    for (let x = 0; x < first[0]; x++) if (near(pixel(end, x, row), [0xe0, 0x20, 0x20])) red++;
    assert.ok(red > 20, `${red} red pixels left of the first blue bar`);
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

  test("draws a progress ring: the track from the start, the value sweeping in over it, the total in the centre", async () => {
    // When
    const request = (values) => ({ scene: "chart", duration: 2, args: { type: "donut", data: [72], max: 100, labels: false, values } });
    const { directory, files } = await draw(request(true), cache, [], FORMAT);
    const bare = await draw(request(false), cache, [], FORMAT);

    // Then: at the start, the track alone
    const start = await png(join(directory, files[0]));
    assert.equal(onRing(start, 0.36)[3], 0);
    assert.ok(near(onRing(start, 0.86), TRACK, 3), `the track is ${onRing(start, 0.86)}`);

    // Then: at the end, 72 of 100 blue and the rest the track
    const end = await png(join(directory, files[59]));
    for (const share of [0.05, 0.36, 0.68]) assert.ok(near(onRing(end, share), BLUE), `${share} of the turn is ${onRing(end, share)}`);
    for (const share of [0.78, 0.86, 0.95]) assert.ok(near(onRing(end, share), TRACK, 3), `${share} of the turn is ${onRing(end, share)}`);

    // Then: the value is written in the centre unless values is false
    const centre = [RING.cx - 60, RING.cy - 40, RING.cx + 60, RING.cy + 40];
    assert.ok(ink(end, ...centre) > 100);
    assert.equal(ink(await png(join(bare.directory, bare.files[59])), ...centre), 0);
  });

  test("sweeps the ring clockwise from 12 o'clock with the line's progress", async () => {
    // When: at 0.9 s the line's progress is 0.5, so the sweep is at 0.36 of the turn
    const { directory, files } = await draw({ scene: "chart", duration: 2, args: { type: "donut", data: [72], max: 100, labels: false } }, cache, [], FORMAT);

    // Then
    const half = await png(join(directory, files[27]));
    assert.ok(near(onRing(half, 0.2), BLUE), `0.2 of the turn is ${onRing(half, 0.2)}`);
    assert.equal(onRing(half, 0.55)[3], 0);
  });

  test("colours several segments from color toward muted, with gaps between them", async () => {
    // When
    const { directory, files } = await draw({ scene: "chart", duration: 2, args: { type: "donut", data: [1, 1, 1, 1], labels: false } }, cache, [], FORMAT);

    // Then
    const end = await png(join(directory, files[59]));
    [0, 1, 2, 3].forEach((index) => {
      const expected = mix(BLUE, MUTED, index / 4);
      assert.ok(near(onRing(end, index / 4 + 0.125), expected, 3), `segment ${index} is ${onRing(end, index / 4 + 0.125)}, not ${expected}`);
      assert.ok(onRing(end, index / 4)[3] < 64, `no gap before segment ${index}`);
    });
  });

  test("mutes every segment but the highlight, and takes a data entry's color", async () => {
    // When
    const highlighted = await draw({ scene: "chart", duration: 2, args: { type: "donut", data: [1, 1, 1, 1], highlight: 2, labels: false } }, cache, [], FORMAT);
    const data = [{ label: "A", value: 1, color: "#e02020" }, { label: "B", value: 1 }];
    const coloured = await draw({ scene: "chart", duration: 2, args: { type: "donut", data, labels: false } }, cache, [], FORMAT);

    // Then
    const one = await png(join(highlighted.directory, highlighted.files[59]));
    assert.ok(near(onRing(one, 0.625), BLUE), `the highlight is ${onRing(one, 0.625)}`);
    for (const share of [0.125, 0.375, 0.875]) assert.ok(near(onRing(one, share), MUTED, 3), `${share} of the turn is ${onRing(one, share)}`);
    const two = await png(join(coloured.directory, coloured.files[59]));
    assert.ok(near(onRing(two, 0.25), [0xe0, 0x20, 0x20], 3), `the coloured entry is ${onRing(two, 0.25)}`);
    assert.ok(near(onRing(two, 0.75), mix(BLUE, MUTED, 0.5), 3), `the second entry is ${onRing(two, 0.75)}`);
  });

  test("lays its legend right of the ring in a landscape picture and under it in a portrait one", async () => {
    // When
    const wide = await draw({ scene: "chart", duration: 2, args: { type: "donut" } }, cache, [], FORMAT);
    const tall = await draw({ scene: "chart", duration: 2, args: { type: "donut" } }, cache, [], { size: [540, 960], fps: 30 });

    // Then: the ring fills the height, the legend the room right of it
    const landscape = await png(join(wide.directory, wide.files[59]));
    assert.ok(ink(landscape, 640, 80, 879, 459) > 200, "no legend on the right");
    const portrait = await png(join(tall.directory, tall.files[59]));
    assert.ok(ink(portrait, 80, 700, 459, 879) > 200, "no legend at the bottom");
  });

  test("shows every legend row whole by the end, a last value small or 0 among them", async () => {
    for (const values of [[90, 8, 2], [90, 10, 0]]) {
      // When
      const data = values.map((value, index) => ({ label: ["Alpha", "Beta", "Gamma"][index], value }));
      const { directory, files } = await draw({ scene: "chart", duration: 2, args: { type: "donut", data } }, cache, [], FORMAT);

      // Then: the third row, about 1.8 font sizes under the middle row, is drawn at full opacity
      const end = await png(join(directory, files[59]));
      const size = fontSize(...FORMAT.size);
      const row = Math.round(270 + 1.8 * size - 0.34 * size);
      assert.ok(opaqueness(end, 640, row - 6, 879, row + 6) > 240, `${values}: the last row is faint`);
    }
  });

  test("shows a value too small for two full gaps as an arc", async () => {
    // When
    const { directory, files } = await draw({ scene: "chart", duration: 2, args: { type: "donut", data: [90, 9, 1], labels: false } }, cache, [], FORMAT);

    // Then
    const end = await png(join(directory, files[59]));
    assert.ok(onRing(end, 0.995)[3] > 240, `the 1% value is ${onRing(end, 0.995)}`);
  });

  test("fills the ring with values written to add up to max", async () => {
    // When
    const { directory, files } = await draw({ scene: "chart", duration: 2, args: { type: "donut", data: [0.1, 0.2], max: 0.3, labels: false } }, cache, [], FORMAT);

    // Then: no track before 12 o'clock
    const end = await png(join(directory, files[59]));
    assert.ok(!near(onRing(end, 0.98), TRACK, 3), `the end of the turn is the track, ${onRing(end, 0.98)}`);
  });

  test("draws the same bytes on one page and split over four", async () => {
    for (const type of ["bar", "line", "donut"]) {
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
    assert.match(result.stderr, /type: expected one of bar, line, donut/);
  });

  for (const [args, message] of [
    [{ type: "donut", data: [40, 30], max: 50 }, /max: expected at least the sum of the values, 70, found 50/],
    [{ type: "donut", data: [40, -3] }, /data\[1\]\.value: expected a number of 0 or more, found -3/],
    [{ type: "donut", thickness: 0 }, /thickness: expected a number above 0 and up to 1, found 0/],
    [{ type: "donut", thickness: 1.2 }, /thickness: expected a number above 0 and up to 1, found 1\.2/],
    [{ type: "donut", data: [{ label: "A", value: 1, color: "bleu" }] }, /data\[0\]\.color: "bleu" is neither a theme colour/],
  ]) {
    test(`stops on ${JSON.stringify(args)}`, async () => {
      const result = await run(documentOf({ scene: "chart", duration: 1, args }, FORMAT), ["--cache", cache]);
      assert.equal(result.code, 1);
      assert.match(result.stderr, /the scene "chart" failed: /);
      assert.match(result.stderr, message);
    });
  }
});
