import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { absolute, between, commands, pairs, pathString, shapePath } from "../../../packs/graphics/tools/render/page/common/outline.js";
import { covered, documentOf, draw, png, remove, run, temporary } from "./support.js";

function element(tagName, attributes) {
  return { tagName, getAttribute: (name) => (name in attributes ? String(attributes[name]) : null) };
}

function ring(cx, cy, r, count = 33) {
  const points = Array.from({ length: count - 1 }, (_, index) => {
    const angle = (index / (count - 1)) * 2 * Math.PI;
    return [cx + r * Math.cos(angle), cy + r * Math.sin(angle)];
  });
  return { points: [...points, points[0]], closed: true };
}

function close(a, b) {
  a.forEach((point, index) => {
    assert.ok(Math.hypot(point[0] - b[index][0], point[1] - b[index][1]) < 1e-9, `${point} is not ${b[index]}`);
  });
}

describe("outline", () => {
  test("reads numbers run together and arc flags without separators", () => {
    const sut = commands("M2 9.5a.53.53 0 0 1 .95 0A1 1 0 011-2");
    assert.deepEqual(sut, [
      { command: "M", values: [2, 9.5] },
      { command: "a", values: [0.53, 0.53, 0, 0, 1, 0.95, 0] },
      { command: "A", values: [1, 1, 0, 0, 1, 1, -2] },
    ]);
  });

  test("writes every command absolute, a move's further pairs as lines, and splits subpaths", () => {
    // When
    const sut = absolute("M20 6 9 17l-5-5m1 1h2v1zl1 1");

    // Then
    assert.deepEqual(sut.map(pathString), ["M20 6 L9 17 L4 12", "M5 13 L7 13 L7 14 Z", "M5 13 L6 14"]);
  });

  test("turns shapes into path data", () => {
    assert.equal(shapePath(element("line", { x1: 1, y1: 2, x2: 3, y2: 4 })), "M1 2L3 4");
    assert.equal(shapePath(element("polygon", { points: "1,2 3,4 5,6" })), "M1 2L3 4L5 6Z");
    assert.equal(shapePath(element("circle", { cx: 12, cy: 12, r: 10 })), "M2 12A10 10 0 1 0 22 12A10 10 0 1 0 2 12Z");
    assert.equal(
      shapePath(element("rect", { x: 2, y: 4, width: 20, height: 16, rx: 2 })),
      "M4 4H20A2 2 0 0 1 22 6V18A2 2 0 0 1 20 20H4A2 2 0 0 1 2 18V6A2 2 0 0 1 4 4Z",
    );
  });

  test("a morph starts on the source's points and ends on the target's", () => {
    // Given
    const source = [ring(12, 12, 10)];
    const target = [ring(8, 10, 4)];

    // When
    const [pair] = pairs(source, target);

    // Then
    close(between(pair, 0), source[0].points);
    const end = between(pair, 1);
    const radii = end.map(([x, y]) => Math.hypot(x - 8, y - 10));
    radii.forEach((r) => assert.ok(Math.abs(r - 4) < 1e-9));
  });

  test("a ring moved onto itself turned does not pass through its centre", () => {
    // Given: the same circle read from a point a third of the way round
    const source = ring(12, 12, 10);
    const turned = { points: [...source.points.slice(11, -1), ...source.points.slice(0, 12)], closed: true };

    // When
    const [pair] = pairs([source], [turned]);

    // Then: halfway, every point is still on the circle
    for (const [x, y] of between(pair, 0.5)) assert.ok(Math.abs(Math.hypot(x - 12, y - 12) - 10) < 1e-9);
  });

  test("pairs every subpath of the side with more, each left over with the nearest of the other", () => {
    // Given
    const source = [ring(6, 6, 3)];
    const target = [ring(6, 6, 3), ring(18, 18, 3)];

    // When
    const sut = pairs(source, target);

    // Then: one pair stays put and the other grows out of it
    assert.equal(sut.length, 2);
    close(between(sut[0], 1), between(sut[0], 0));
    const grown = between(sut[1], 1);
    grown.forEach(([x, y]) => assert.ok(Math.abs(Math.hypot(x - 18, y - 18) - 3) < 1e-9));
  });
});

async function digest(directory, file) {
  return createHash("sha256").update(await readFile(join(directory, file))).digest("hex");
}

describe("morph", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  const format = { size: [240, 240], fps: 30 };

  test("draws nothing before its start", async () => {
    const { directory, files } = await draw({ scene: "morph", duration: 0.5, args: { at: 0.2 } }, cache, [], format);
    assert.equal(covered(await png(join(directory, files[0]))), 0);
    assert.ok(covered(await png(join(directory, files[12]))) > 0);
  });

  test("draws its first icon's stroke along its length", async () => {
    // When: the stroke of check is drawn over 0.6 s from 0
    const { directory, files } = await draw(
      { scene: "morph", duration: 1, args: { icons: ["check"], at: 0, badge: false }, quality: { blur: 1 } },
      cache,
      [],
      format,
    );

    // Then
    const part = covered(await png(join(directory, files[9])), 128);
    const whole = covered(await png(join(directory, files[24])), 128);
    assert.ok(part > 0.2 * whole && part < 0.8 * whole, `${part} of ${whole}`);
  });

  test("after a change the picture is the next icon as drawn alone", async () => {
    // Given
    const args = { at: 0, hold: 0.5, morph: 0.5, draw: false };

    // When
    const changed = await draw({ scene: "morph", duration: 2, args: { ...args, icons: ["bell", "check"] } }, cache, [], format);
    const alone = await draw({ scene: "morph", duration: 2, args: { ...args, icons: ["check"] } }, cache, [], format);

    // Then
    assert.equal(await digest(changed.directory, changed.files[45]), await digest(alone.directory, alone.files[45]));
  });

  test("keeps its strokes whole through a change", async () => {
    // When: bell turns into heart from 0.5 s to 1 s
    const { directory, files } = await draw(
      { scene: "morph", duration: 1.2, args: { icons: ["bell", "heart"], at: 0, hold: 0.5, morph: 0.5, draw: false, badge: false } },
      cache,
      [],
      format,
    );

    // Then
    const ink = await Promise.all(files.map(async (file) => covered(await png(join(directory, file)), 128)));
    const least = Math.min(ink[14], ink[31]);
    for (let frame = 15; frame < 30; frame++) assert.ok(ink[frame] > 0.6 * least, `frame ${frame}: ${ink[frame]} of ${least}`);
  });

  test("puts a caption under the badge", async () => {
    // When
    const named = await draw({ scene: "morph", duration: 1, args: { icons: [{ icon: "check", label: "Done" }] } }, cache, [], format);
    const bare = await draw({ scene: "morph", duration: 1, args: { icons: ["check"] } }, cache, [], format);

    // Then: the caption is ink below the badge, which it pushes up
    const below = (image) => {
      let count = 0;
      for (let y = 215; y < image.height; y++) for (let x = 0; x < image.width; x++) if (image.data[(y * image.width + x) * 4 + 3] > 128) count++;
      return count;
    };
    assert.ok(below(await png(join(named.directory, named.files[29]))) > 50);
    assert.equal(below(await png(join(bare.directory, bare.files[29]))), 0);
  });

  test("draws the same bytes in any split of its frames", async () => {
    const request = { scene: "morph", duration: 2.4, args: { icons: ["bell", "circle-check", "heart"], hold: 0.3 } };
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"], format);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"], format);
    for (let index = 0; index < whole.files.length; index++) {
      assert.equal(await digest(split.directory, split.files[index]), await digest(whole.directory, whole.files[index]), whole.files[index]);
    }
  });

  test("stops on an icon Lucide does not have", async () => {
    const result = await run(documentOf({ scene: "morph", duration: 1, args: { icons: ["bell", "nope"] } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the scene "morph" failed: no Lucide icon is named "nope"/);
  });

  test("stops on a badge that is not a colour or false", async () => {
    const result = await run(documentOf({ scene: "morph", duration: 1, args: { badge: 3 } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /badge: 3 is neither a theme colour \(accent, background, shadow, text\) nor a CSS colour/);
  });
});
