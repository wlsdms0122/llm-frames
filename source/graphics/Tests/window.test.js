import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { chromeSize, defaults, kind, quality, screenSize } from "../../../packs/graphics/tools/render/page/scenes/window.js";
import { documentOf, draw, png, pixel, remove, run, temporary, writePicture, writeVideo } from "./support.js";

const RED = [230, 40, 40];
const GREEN = [40, 200, 60];
const BLUE = [40, 60, 230];
const LIGHT_BAR = [0xf2, 0xf2, 0xf4];
const LIGHT_FIELD = [0xe3, 0xe3, 0xe6];
const DARK_BAR = [0x2c, 0x2c, 0x2e];

function near(actual, expected, tolerance, label) {
  const distance = Math.max(...expected.map((value, index) => Math.abs(actual[index] - value)));
  assert.ok(distance <= tolerance, `${label}: ${actual} is not near ${expected}`);
}

// The colour of `colours` nearest to `actual`, which the video's encoding moves by a few steps.
function nearest(actual, colours) {
  const distance = (colour) => Math.max(...colour.map((value, index) => Math.abs(actual[index] - value)));
  return colours.reduce((best, colour) => (distance(colour) < distance(best) ? colour : best));
}

async function frame(drawn, index) {
  return png(join(drawn.directory, drawn.files[index]));
}

async function digest(directory, file) {
  return createHash("sha256").update(await readFile(join(directory, file))).digest("hex");
}

// The window at rest in a `w` by `h` picture, for a screen `width` by `height` under `chrome`: its left, top, width and
// height in pixels, centred, as wide as `fit` of the picture unless that makes it taller than min(0.9, `fit` + 0.05) of it.
function restRect(w, h, fit, [width, height], chrome) {
  const tall = (chromeSize(width, chrome).bar + height) / width;
  const shown = Math.min(fit * w, (Math.min(0.9, fit + 0.05) * h) / tall);
  return { left: (w - shown) / 2, top: (h - shown * tall) / 2, width: shown, height: shown * tall };
}

// The box of the pixels whose alpha is above 128: [left, top, right, bottom], right and bottom past the last pixel.
function opaqueBox(image) {
  let [left, top, right, bottom] = [image.width, image.height, 0, 0];
  for (let y = 0; y < image.height; y++) {
    for (let x = 0; x < image.width; x++) {
      if (pixel(image, x, y)[3] <= 128) continue;
      left = Math.min(left, x);
      top = Math.min(top, y);
      right = Math.max(right, x + 1);
      bottom = Math.max(bottom, y + 1);
    }
  }
  return [left, top, right, bottom];
}

describe("window layout", () => {
  test("is a canvas scene drawn with supersampling and blur", () => {
    assert.equal(kind, "canvas");
    assert.deepEqual(quality, { supersample: 2, blur: 5 });
    assert.equal(defaults.chrome, "browser");
    assert.equal(defaults.move, "rise");
  });

  test("keeps the media's size up to 3840 on the longer side", () => {
    assert.deepEqual(screenSize(1920, 1080), [1920, 1080]);
    assert.deepEqual(screenSize(120, 260), [120, 260]);
    assert.deepEqual(screenSize(5120, 2880), [3840, 2160]);
    assert.deepEqual(screenSize(1000, 8000), [480, 3840]);
  });

  test("scales its bar and corners with the screen's width against 1920", () => {
    assert.deepEqual(chromeSize(1920, "browser"), { bar: 88, corner: 20, unit: 1 });
    assert.deepEqual(chromeSize(3840, "app"), { bar: 112, corner: 40, unit: 2 });
    assert.deepEqual(chromeSize(960, "none"), { bar: 0, corner: 10, unit: 0.5 });
  });
});

describe("window", () => {
  let cache;
  let video;
  let full;
  before(async () => {
    cache = await temporary();
    video = join(cache, "colours.mp4");
    await writeVideo(video, 320, 180, 10, [RED, GREEN, BLUE]);
    full = join(cache, "full.png");
    await writePicture(full, 1920, 1080, () => BLUE);
  });
  after(async () => {
    await remove(cache);
  });

  const format = { size: [640, 360], fps: 10 };
  const draft = { draft: true };

  test("draws its placeholder in an opaque window and leaves the picture's corners transparent", async () => {
    // When
    const drawn = await draw({ scene: "window", duration: 0.1, args: { move: "still" }, quality: draft }, cache, [], format);

    // Then
    const image = await frame(drawn, 0);
    const rect = restRect(640, 360, 0.8, [1920, 1080], "browser");
    assert.equal(pixel(image, 320, 180)[3], 255);
    assert.equal(pixel(image, Math.round(rect.left + 4), 180)[3], 255);
    assert.equal(pixel(image, Math.round(rect.left + rect.width - 4), Math.round(rect.top + rect.height - 8))[3], 255);
    for (const [x, y] of [[0, 0], [639, 0], [0, 359], [639, 359]]) assert.equal(pixel(image, x, y)[3], 0, `the corner ${x}, ${y}`);
  });

  test("centres the window at rest with move still, as wide as fit allows", async () => {
    // When
    const drawn = await draw({ scene: "window", duration: 0.1, args: { move: "still", shadow: 0 }, quality: { blur: 1 } }, cache, [], format);

    // Then
    const [left, top, right, bottom] = opaqueBox(await frame(drawn, 0));
    const rect = restRect(640, 360, 0.8, [1920, 1080], "browser");
    assert.ok(Math.abs((left + right) / 2 - 320) <= 1, `centred across: ${left} to ${right}`);
    assert.ok(Math.abs((top + bottom) / 2 - 180) <= 1, `centred down: ${top} to ${bottom}`);
    assert.ok(Math.abs(right - left - rect.width) <= 2, `${right - left} wide, not ${rect.width}`);
    assert.ok(Math.abs(bottom - top - rect.height) <= 2, `${bottom - top} tall, not ${rect.height}`);
  });

  test("shows a screenshot on its screen", async () => {
    // Given
    const screenshot = join(cache, "blue.png");
    await writePicture(screenshot, 320, 180, () => BLUE);

    // When
    const drawn = await draw({ scene: "window", duration: 0.1, args: { media: screenshot, move: "still" }, quality: draft }, cache, [], format);

    // Then
    near(pixel(await frame(drawn, 0), 320, 190), [...BLUE, 255], 10, "the screen's centre");
  });

  test("shows the crop of its media, at the crop's aspect", async () => {
    // Given: red on the left half, green on the right
    const screenshot = join(cache, "halves.png");
    await writePicture(screenshot, 200, 100, (x) => (x < 100 ? RED : GREEN));
    const request = { scene: "window", duration: 0.1, args: { media: screenshot, move: "still", crop: [100, 0, 100, 100], shadow: 0 }, quality: draft };

    // When
    const image = await frame(await draw(request, cache, [], format), 0);

    // Then
    near(pixel(image, 320, 200), [...GREEN, 255], 10, "the right crop");
    const [left, top, right, bottom] = opaqueBox(image);
    const rect = restRect(640, 360, 0.8, [100, 100], "browser");
    assert.ok(Math.abs(right - left - rect.width) <= 2 && Math.abs(bottom - top - rect.height) <= 2, `${right - left} by ${bottom - top}`);
  });

  test("shows the recording at in + frame time × speed", async () => {
    // When: frame f shows the recording at 0.55 + 0.2 f seconds
    const drawn = await draw(
      { scene: "window", duration: 0.9, args: { media: video, in: 0.55, speed: 2, move: "still" }, quality: draft },
      cache,
      [],
      format,
    );

    // Then: red for its first second, green for its second, blue for its third
    const shown = async (index) => {
      const colour = pixel(await frame(drawn, index), 320, 190);
      near(colour, [...nearest(colour, [RED, GREEN, BLUE]), 255], 40, `frame ${index}`);
      return nearest(colour, [RED, GREEN, BLUE]);
    };
    assert.deepEqual(await shown(0), RED, "frame 0 at 0.55 s");
    assert.deepEqual(await shown(4), GREEN, "frame 4 at 1.35 s");
    assert.deepEqual(await shown(8), BLUE, "frame 8 at 2.15 s");
  });

  test("draws a browser bar, an app bar or none over the screen, in light or dark", async () => {
    // Given: a 1920 x 1080 screenshot, so the browser bar is 88 pixels and the app bar 56, shown at 480 / 1920
    const wide = { size: [960, 540], fps: 10 };
    const sample = async (chrome, appearance = "light") => {
      const args = { media: full, move: "still", fit: 0.5, chrome, appearance };
      const image = await frame(await draw({ scene: "window", duration: 0.1, args, quality: draft }, cache, [], wide), 0);
      const { top } = restRect(960, 540, 0.5, [1920, 1080], chrome);
      return {
        high: pixel(image, 648, Math.round(top + 7)),
        low: pixel(image, 648, Math.round(top + 18)),
        field: pixel(image, 400, Math.round(top + 11)),
      };
    };

    // When
    const browser = await sample("browser");
    const app = await sample("app");
    const none = await sample("none");
    const dark = await sample("browser", "dark");

    // Then
    near(browser.high, [...LIGHT_BAR, 255], 12, "browser, high");
    near(browser.low, [...LIGHT_BAR, 255], 12, "browser, low");
    near(browser.field, [...LIGHT_FIELD, 255], 12, "browser, its address field");
    near(app.high, [...LIGHT_BAR, 255], 12, "app, high");
    near(app.low, [...BLUE, 255], 12, "app, low");
    near(app.field, [...LIGHT_BAR, 255], 12, "app, where a browser's field is");
    near(none.high, [...BLUE, 255], 12, "none, high");
    near(none.low, [...BLUE, 255], 12, "none, low");
    near(dark.low, [...DARK_BAR, 255], 12, "dark browser, low");
  });

  test("casts a soft shadow under the window, and none with shadow 0", async () => {
    // Given: just under the window's bottom edge
    const rect = restRect(640, 360, 0.8, [1920, 1080], "browser");
    const under = [320, Math.round(rect.top + rect.height + 4)];
    const request = (shadow) => ({ scene: "window", duration: 0.1, args: { move: "still", shadow }, quality: draft });

    // When
    const cast = await frame(await draw(request(0.35), cache, [], format), 0);
    const none = await frame(await draw(request(0), cache, [], format), 0);

    // Then
    assert.ok(pixel(cast, ...under)[3] > 10, `the shadow's alpha is ${pixel(cast, ...under)[3]}`);
    assert.equal(pixel(none, ...under)[3], 0);
  });

  test("draws the same bytes in any split of its frames", async () => {
    const request = { scene: "window", duration: 2.4, args: { media: video, in: 0.2 }, quality: { blur: 2 } };
    const small = { size: [160, 90], fps: 30 };
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"], small);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"], small);
    assert.equal(split.files.length, whole.files.length);
    for (let index = 0; index < whole.files.length; index++) {
      assert.equal(await digest(split.directory, split.files[index]), await digest(whole.directory, whole.files[index]), whole.files[index]);
    }
  });

  for (const [args, message] of [
    [{ media: "screen.gif" }, /media: expected a \.png, \.jpg, \.mp4, \.mov or \.webm file, found "screen\.gif"/],
    [{ media: "screen.png" }, /media: expected an absolute path, found "screen\.png"/],
    [{ chrome: "tab" }, /chrome: expected one of browser, app, none, found "tab"/],
    [{ appearance: "sepia" }, /appearance: expected one of light, dark, found "sepia"/],
    [{ shadow: 1.5 }, /shadow: expected a number from 0 to 1, found 1\.5/],
    [{ shadow: -0.1 }, /shadow: expected a number from 0 to 1, found -0\.1/],
    [{ move: "spin" }, /move: expected one of rise, tilt, push, float, still, found "spin"/],
    [{ keys: [{ at: 0, spin: 3 }] }, /keys\[0\]: unknown key "spin"/],
    [{ keys: [] }, /keys: expected a list of at least one key, found \[\]/],
    [{ crop: [0, 0, 0, 10] }, /crop: expected \[x, y, width, height\]/],
    [{ fit: 0 }, /fit: expected a number above 0, found 0/],
  ]) {
    test(`stops on ${JSON.stringify(args)}`, async () => {
      const result = await run(documentOf({ scene: "window", duration: 0.1, args, quality: draft }, format), ["--cache", cache]);
      assert.equal(result.code, 1);
      assert.match(result.stderr, /the scene "window" failed: /);
      assert.match(result.stderr, message);
    });
  }
});
