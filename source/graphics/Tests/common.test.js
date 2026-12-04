import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { bounceOut, curves, ease } from "../../../packs/graphics/tools/render/page/common/ease.js";
import { keyed } from "../../../packs/graphics/tools/render/page/common/keys.js";
import { seeded } from "../../../packs/graphics/tools/render/page/common/random.js";
import { frameCount, sampleTimes } from "../../../packs/graphics/tools/render/page/common/sampling.js";
import { emphasis } from "../../../packs/graphics/tools/render/page/common/text.js";

describe("sampleTimes", () => {
  test("spreads blur samples over the shutter, centred on the frame", () => {
    // When
    const sut = sampleTimes(10, 30, 5, 0.5);

    // Then
    const expected = [0.32667, 0.33, 0.33333, 0.33667, 0.34];
    sut.forEach((time, index) => assert.ok(Math.abs(time - expected[index]) < 5e-6, `${time} is not ${expected[index]}`));
  });

  test("clamps samples before 0 to 0", () => {
    // When
    const sut = sampleTimes(0, 30, 5, 0.5);

    // Then
    assert.deepEqual(sut.slice(0, 3), [0, 0, 0]);
    assert.ok(sut[3] > 0);
  });

  test("draws one sample at the frame's time without blur", () => {
    assert.deepEqual(sampleTimes(3, 30, 1, 0.5), [0.1]);
  });

  test("counts at least one frame", () => {
    assert.equal(frameCount(0.01, 30), 1);
    assert.equal(frameCount(1.5, 30), 45);
  });
});

describe("ease", () => {
  test("every curve runs from 0 to 1", () => {
    for (const [name, curve] of Object.entries(curves)) {
      assert.ok(Math.abs(curve(0)) < 1e-9, `${name} at 0`);
      assert.ok(Math.abs(curve(1) - 1) < 2e-3, `${name} at 1`);
    }
  });

  test("the expo curves leave 0 and reach 1 without a jump", () => {
    for (const name of ["expoIn", "expoOut", "expoInOut"]) {
      assert.ok(curves[name](1e-9) < 1e-6, `${name} just after 0`);
      assert.ok(curves[name](1 - 1e-9) > 1 - 1e-6, `${name} just before 1`);
    }
  });

  test("clamps its input", () => {
    assert.equal(ease("out", -1), 0);
    assert.equal(ease("out", 2), 1);
  });

  test("bounceOut lands on 1", () => {
    assert.ok(Math.abs(bounceOut(1) - 1) < 1e-9);
  });
});

describe("keyed", () => {
  test("interpolates each value over the keys that hold it, with the ease of the key it ends on", () => {
    // Given
    const keys = [
      { at: 0, x: 0, y: 10 },
      { at: 1, x: 10 },
      { at: 2, y: 30, ease: "linear" },
    ];

    // When
    const sut = keyed(keys, 1.5);

    // Then
    assert.equal(sut.x, 10);
    assert.equal(sut.y, 25);
  });

  test("holds the first value before the keys and the last after them", () => {
    const keys = [{ at: 1, x: 2 }, { at: 2, x: 4 }];
    assert.equal(keyed(keys, 0).x, 2);
    assert.equal(keyed(keys, 3).x, 4);
  });

  test("takes inOut where a key names no ease", () => {
    assert.equal(keyed([{ at: 0, x: 0 }, { at: 1, x: 1 }], 0.25).x, 4 * 0.25 ** 3);
  });
});

describe("seeded", () => {
  test("gives the same numbers for the same seed, in [0, 1)", () => {
    const first = seeded(7);
    const second = seeded(7);
    for (let index = 0; index < 100; index++) {
      const value = first();
      assert.equal(value, second());
      assert.ok(value >= 0 && value < 1);
    }
  });

  test("starts a seed of 0 as 1", () => {
    assert.equal(seeded(0)(), seeded(1)());
  });
});

describe("emphasis", () => {
  test("splits accent and marked runs and drops their marks", () => {
    assert.deepEqual(emphasis("a **b** c ==d=="), [
      { text: "a ", style: "plain" },
      { text: "b", style: "accent" },
      { text: " c ", style: "plain" },
      { text: "d", style: "marker" },
    ]);
  });
});
