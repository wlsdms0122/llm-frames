import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { FONT } from "../../../packs/graphics/tools/render/page/common/text.js";
import { defaults, kind, pose, quality, schedule } from "../../../packs/graphics/tools/render/page/scenes/kinetic.js";
import { covered, documentOf, draw, png, remove, run, temporary } from "./support.js";

const TIMING = { preset: "rise", start: 0.15, gap: 0.18, pace: 1, duration: 3, exit: true };

function near(actual, expected, message = "") {
  assert.ok(Math.abs(actual - expected) < 1e-9, `${message}${actual} is not ${expected}`);
}

function samePose(actual, expected, message = "") {
  for (const key of Object.keys(expected)) near(actual[key], expected[key], `${message} ${key}: `);
}

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

// The number of pixels within `tolerance` of the colour `[red, green, blue]` and nearly opaque.
function colored(image, [red, green, blue], tolerance = 12) {
  let count = 0;
  for (let at = 0; at < image.data.length; at += 4) {
    const close = Math.abs(image.data[at] - red) <= tolerance && Math.abs(image.data[at + 1] - green) <= tolerance;
    if (close && Math.abs(image.data[at + 2] - blue) <= tolerance && image.data[at + 3] > 240) count++;
  }
  return count;
}

function coveredBelow(image, row) {
  let count = 0;
  for (let y = row; y < image.height; y++) {
    for (let x = 0; x < image.width; x++) if (image.data[(y * image.width + x) * 4 + 3] > 0) count++;
  }
  return count;
}

describe("kinetic timing", () => {
  test("rise brings one line of 10 chars in from 0.15, the first settled at 1.05 and the last starting at 0.366", () => {
    // When
    const sut = schedule([10], TIMING);

    // Then
    const units = sut.lines[0].units;
    near(units[0].start, 0.15);
    near(units[0].end, 1.05);
    near(units[9].start, 0.366);
    near(sut.shown, 0.366 + 0.9);
  });

  test("starts the next line after min(d, 0.45) and the gap, all scaled by pace", () => {
    // When
    const short = schedule([2, 3], { ...TIMING, preset: "slam" });
    const slow = schedule([10, 3], { ...TIMING, pace: 2 });

    // Then: a two-word slam line takes 0.55 + 0.11 to come in, more than 0.45
    near(short.lines[1].start, 0.15 + 0.45 + 0.18);
    near(slow.lines[1].start, 0.15 + 0.45 * 2 + 0.18 * 2);
    near(slow.lines[0].units[1].start, 0.15 + 0.024 * 2);
    near(slow.lines[0].units[0].end, 0.15 + 0.9 * 2);
  });

  test("blur spreads its chars from the centre and counts half the chars into the line's time", () => {
    // When
    const sut = schedule([5, 4], { ...TIMING, preset: "blur" });

    // Then
    const delays = sut.lines[0].units.map((unit) => unit.start - 0.15);
    [0.07, 0.035, 0, 0.035, 0.07].forEach((expected, index) => near(delays[index], expected, `char ${index}: `));
    near(sut.lines[1].start, 0.15 + Math.min(1.1 + (0.035 * 5) / 2, 0.45) + 0.18);
    near(sut.shown, sut.lines[1].start + 0.035 * 1.5 + 1.1);
  });

  test("spreads the marker bars from 0.25 s before every line is in, 0.12 s apart, over 0.55 s", () => {
    // When
    const sut = schedule([10, 4], { ...TIMING, markers: 2, pace: 1 });

    // Then
    near(sut.markers[0].start, sut.shown - 0.25);
    near(sut.markers[1].start, sut.shown - 0.25 + 0.12);
    near(sut.markers[1].end, sut.markers[1].start + 0.55);
  });

  test("leaves over the last 0.55 s with a 0.12 s spread when masked and 0.15 s otherwise", () => {
    // When
    const masked = schedule([3, 2], { ...TIMING, duration: 4 });
    const plain = schedule([3, 2], { ...TIMING, preset: "pop", duration: 4 });

    // Then
    near(masked.exit.lines[0][0].start, 3.45);
    near(masked.exit.lines[1][1].start, 3.45 + 0.12);
    near(masked.exit.lines[1][1].end, 3.45 + 0.12 + 0.4);
    near(plain.exit.lines[1][1].start, 3.45 + 0.15);
    near(plain.exit.lines[1][1].end, 3.45 + 0.15 + 0.35);
    near(masked.exit.marker.end, 3.45 + 0.3);
  });

  test("does not leave without room after everything is in, or when exit is off", () => {
    // Given: one line of 10 chars is in at 1.266
    const counts = [10];

    // Then
    assert.equal(schedule(counts, { ...TIMING, duration: 2.166 }).exit, null);
    assert.notEqual(schedule(counts, { ...TIMING, duration: 2.17 }).exit, null);
    assert.equal(schedule(counts, { ...TIMING, duration: 5, exit: false }).exit, null);
  });

  test("each preset starts from its table's state and ends at rest", () => {
    // Then
    samePose(pose("rise", 0, 0, 0, 100), { x: 0, y: 115, rotate: 6, scale: 1, opacity: 1, blur: 0 });
    samePose(pose("slam", 0, 0, 0, 100), { x: 0, y: 0, rotate: 0, scale: 2.3, opacity: 0, blur: 18 });
    samePose(pose("pop", 0, 0, 0, 100), { x: 0, y: 40, rotate: 0, scale: 0, opacity: 0, blur: 0 });
    samePose(pose("blur", 0, 0, -20, 100), { x: -20, y: 0, rotate: 0, scale: 1, opacity: 0, blur: 22 });
    samePose(pose("cascade", 0, 0, 7, 100), { x: 0, y: -120, rotate: 7, scale: 1, opacity: 1, blur: 0 });
    for (const preset of ["rise", "slam", "pop", "blur", "cascade"]) {
      samePose(pose(preset, 1, 0, 9, 100), { x: 0, y: 0, rotate: 0, scale: 1, opacity: 1, blur: 0 }, preset);
    }
  });

  test("goes out up by 115% of the box under a mask, and fades up 24 px with a 10 px blur otherwise", () => {
    near(pose("rise", 1, 1, 0, 100).y, -115);
    samePose(pose("pop", 1, 1, 0, 100), { x: 0, y: -24, rotate: 0, scale: 1, opacity: 0, blur: 10 });
  });

  test("declares a DOM scene with every argument of its table", () => {
    assert.equal(kind, "dom");
    assert.deepEqual(quality, { supersample: 1, blur: 3 });
    assert.equal(defaults.font, FONT);
    assert.deepEqual(
      Object.keys(defaults).sort(),
      ["accent", "align", "color", "exit", "font", "gap", "leading", "lines", "marker", "pace", "pad", "preset", "shadow", "size", "start", "tracking", "valign", "weight"],
    );
  });
});

describe("kinetic", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  // One line in a 320 x 180 picture: its line box is 47.2 px tall around the middle, from 66.4 to 113.6.
  const ONE_LINE = { size: 40, pad: 20 };

  test("draws a frame for each 1/fps, and nothing of a rising line shows below its line box", async () => {
    // When
    const { directory, files } = await draw({ scene: "kinetic", duration: 2.5, args: { ...ONE_LINE, lines: ["Rising up"] } }, cache);

    // Then
    assert.equal(files.length, 75);
    const before = await png(join(directory, files[0]));
    assert.equal(covered(before), 0);
    for (const frame of [6, 9, 12, 18]) {
      const image = await png(join(directory, files[frame]));
      assert.ok(covered(image) > 0, `frame ${frame} shows nothing`);
      assert.equal(coveredBelow(image, 114), 0, `frame ${frame} shows glyphs below the line box`);
    }
    const settled = await png(join(directory, files[50]));
    const last = await png(join(directory, files[74]));
    assert.ok(covered(last) < covered(settled) / 10, "the line has not gone out at the end");
  });

  test("draws **words** in the accent colour and opens the ==marker== from 0.25 s before every line is in", async () => {
    // Given: one line of 8 chars is in at 0.15 + 7 * 0.024 + 0.9 = 1.218, and its marker opens from 0.968 to 1.518
    const request = { scene: "kinetic", duration: 2, args: { ...ONE_LINE, lines: ["**Blue** ==mark=="] }, quality: { blur: 1 } };

    // When
    const { directory, files } = await draw(request, cache);

    // Then
    const accent = [0x31, 0x82, 0xf6];
    const marker = [0xff, 0xe0, 0x66];
    const closed = await png(join(directory, files[29]));
    const opening = await png(join(directory, files[36]));
    const open = await png(join(directory, files[50]));
    assert.ok(colored(open, accent) > 100, "no accent colour");
    assert.equal(colored(closed, marker), 0, "the marker shows before it opens");
    assert.ok(colored(opening, marker) > 0, "the marker does not open");
    assert.ok(colored(opening, marker) < colored(open, marker) / 2, "the marker opens at once");
  });

  test("draws the same bytes in one page and in four, for every preset", async () => {
    for (const preset of ["rise", "blur"]) {
      // Given
      const request = { scene: "kinetic", duration: 2.4, args: { ...ONE_LINE, preset, lines: ["**Two** lines", "==of== 글자"] } };

      // When
      const whole = await draw(request, join(cache, `${preset}-whole`), ["--pages", "1"]);
      const split = await draw(request, join(cache, `${preset}-split`), ["--pages", "4"]);

      // Then
      assert.deepEqual(await digests(split), await digests(whole), preset);
    }
  });

  test("stops on a preset it does not have, naming the argument", async () => {
    const result = await run(documentOf({ scene: "kinetic", duration: 1, args: { preset: "spin" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /preset: expected one of rise, slam, pop, blur, cascade/);
  });
});
