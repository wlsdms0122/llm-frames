import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { FONT } from "../../../packs/graphics/tools/render/page/common/text.js";
import { chips, defaults, isEmoji, kind, quality, simulation } from "../../../packs/graphics/tools/render/page/scenes/drop.js";
import { documentOf, draw, png, remove, run, temporary, TOOL } from "./support.js";

const W = 1920;
const H = 1080;
// A stand-in for the width the canvas measures: 0.6 em a character, about that of the default words in a Latin font.
const measure = (text, size) => [...text].length * size * 0.6;

// The Matter global the page gets, loaded from the vendored classic script.
async function matter() {
  const source = await readFile(join(TOOL, "vendor/matter-js/matter.min.js"), "utf8");
  const module = { exports: {} };
  new Function("module", "exports", source)(module, module.exports);
  return module.exports;
}

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

function snapshot(bodies) {
  return bodies.map((body) => [body.position.x, body.position.y, body.angle]);
}

describe("drop plan", () => {
  test("lets chip i go at at + i * every, one height above the frame, across the middle 70% from the top", () => {
    // When
    const sut = chips(defaults, W, measure);

    // Then
    assert.equal(sut.length, 12);
    sut.forEach((chip, index) => {
      assert.ok(Math.abs(chip.at - (0.1 + index * 0.12)) < 1e-12);
      assert.ok(chip.x >= 0.15 * W && chip.x <= 0.85 * W, `chip ${index} at ${chip.x}`);
      assert.ok(Math.abs(chip.angle) <= (25 * Math.PI) / 180);
      assert.equal(Math.abs(chip.spin), 0.04);
    });
  });

  test("makes white circles of emoji and pills of text, 1.7 times the font size tall", () => {
    // When
    const [text, emoji, , , , , percent] = chips(defaults, W, measure);

    // Then
    const size = 0.06 * W;
    assert.deepEqual([text.shape, text.height, text.width, text.color, text.ink], ["pill", 1.7 * size, measure("Idea", size) + 1.3 * size, "#3182F6", "#FFFFFF"]);
    assert.deepEqual([emoji.shape, emoji.width, emoji.height, emoji.color], ["circle", 1.7 * size, 1.7 * size, "#FFFFFF"]);
    assert.equal(percent.shape, "pill");
    assert.ok(isEmoji("✨") && isEmoji("🎉") && !isEmoji("100%") && !isEmoji("Idea"));
  });

  test("takes the colours in turn, with dark ink on yellow", () => {
    // When
    const sut = chips(defaults, W, measure).filter((chip) => chip.shape === "pill");

    // Then
    assert.deepEqual(sut.slice(0, 3).map((chip) => [chip.color, chip.ink]), [["#3182F6", "#FFFFFF"], ["#FFD23F", "#191F28"], ["#FF6B9A", "#FFFFFF"]]);
  });

  test("drops from both sides in turn, and through the middle tenth from the centre", () => {
    const sides = chips({ ...defaults, from: "sides" }, W, measure);
    sides.forEach((chip, index) => {
      const [low, high] = index % 2 === 0 ? [0.1, 0.25] : [0.75, 0.9];
      assert.ok(chip.x >= low * W && chip.x <= high * W, `chip ${index} at ${chip.x}`);
    });
    for (const chip of chips({ ...defaults, from: "center" }, W, measure)) assert.ok(chip.x >= 0.45 * W && chip.x <= 0.55 * W);
  });

  test("stops on an unknown from or shape, naming the argument", () => {
    assert.throws(() => chips({ ...defaults, from: "left" }, W, measure), /^Error: from: expected one of top, center, sides/);
    assert.throws(() => chips({ ...defaults, items: [{ text: "a", shape: "star" }] }, W, measure), /items\[0\]\.shape: expected one of/);
  });

  test("declares a canvas scene with every argument of its table", () => {
    assert.equal(kind, "canvas");
    assert.deepEqual(quality, { supersample: 2, blur: 5 });
    assert.equal(defaults.font, FONT);
    assert.equal(defaults.size, null);
    assert.deepEqual(
      Object.keys(defaults).sort(),
      ["at", "bounce", "colors", "every", "floor", "font", "from", "ink", "items", "seed", "shadow", "size", "tilt", "walls"],
    );
  });
});

describe("drop physics", () => {
  let Matter;
  before(async () => {
    Matter = await matter();
  });

  const world = (w = W, h = H) => simulation(Matter, chips(defaults, w, measure), { w, h, floor: 0.96, walls: true, bounce: 0.35 });

  test("keeps every chip inside the walls and above the floor, sinking in at most 1% of the height on impact", () => {
    // Given
    const sut = world();

    // When / Then
    for (let frame = 0; frame <= 5 * 30; frame++) {
      const time = frame / 30;
      for (const body of sut(time)) {
        const depth = body.bounds.max.y - 0.96 * H;
        const side = Math.max(-body.bounds.min.x, body.bounds.max.x - W);
        const allowed = time < 3 ? 0.01 * H : 1;
        assert.ok(depth <= allowed, `${time} s: a chip is ${depth} px into the floor`);
        assert.ok(side <= allowed, `${time} s: a chip is ${side} px into a wall`);
      }
    }
  });

  test("comes to rest: the pile does not move from 6 s on", () => {
    for (const [w, h] of [[320, 180], [W, H]]) {
      // Given: the last chip is let go at 1.42
      const sut = world(w, h);
      const resting = snapshot(sut(6));

      // When
      const later = snapshot(sut(8));

      // Then
      assert.equal(later.length, 12);
      assert.deepEqual(later, resting, `${w} x ${h}`);
    }
  });

  test("gives the same world at a time whichever times were asked before it", () => {
    // Given
    const forward = world();
    const back = world();
    const fresh = world();

    // When
    for (let frame = 0; frame <= 60; frame++) forward(frame / 30);
    back(3);

    // Then
    assert.deepEqual(snapshot(back(2)), snapshot(forward(2)));
    assert.deepEqual(snapshot(fresh(2)), snapshot(forward(2)));
  });
});

describe("drop", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("piles chips on the floor, none below it, and the pile is still at the end", async () => {
    // When
    const { directory, files } = await draw({ scene: "drop", duration: 6 }, cache);

    // Then: chips are opaque and their soft shadow is faint, so only shadow falls below 0.96 H = 172.8
    assert.equal(files.length, 180);
    const last = await png(join(directory, files[179]));
    let below = 0;
    let chip = 0;
    for (let y = 0; y < last.height; y++) {
      for (let x = 0; x < last.width; x++) {
        if (last.data[(y * last.width + x) * 4 + 3] < 250) continue;
        if (y >= 174) below++;
        else chip++;
      }
    }
    assert.equal(below, 0);
    assert.ok(chip > 3000, `only ${chip} chip pixels`);
    const [early, late] = await Promise.all([png(join(directory, files[165])), png(join(directory, files[179]))]);
    let changed = 0;
    for (let at = 0; at < late.data.length; at++) if (late.data[at] !== early.data[at]) changed++;
    assert.equal(changed, 0, `${changed} channel values change over the last half second`);
  });

  test("draws the same bytes in one page and in four", async () => {
    // Given
    const request = { scene: "drop", duration: 3 };

    // When
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"]);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"]);

    // Then
    assert.deepEqual(await digests(split), await digests(whole));
  });

  test("stops on an unknown from, naming the argument", async () => {
    const result = await run(documentOf({ scene: "drop", duration: 1, args: { from: "left" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /from: expected one of top, center, sides/);
  });
});
