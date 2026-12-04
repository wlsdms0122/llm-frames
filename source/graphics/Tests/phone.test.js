import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { after, before, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { crc32, deflateSync } from "node:zlib";
import { documentOf, draw, png, pixel, remove, run, temporary } from "./support.js";

const HERE = dirname(fileURLToPath(import.meta.url));
const RED = [230, 40, 40];
const GREEN = [40, 200, 60];
const BLUE = [40, 60, 230];

function hex(colour) {
  return colour.map((value) => value.toString(16).padStart(2, "0")).join("");
}

// Writes an RGB PNG of `width` by `height` whose pixel at x, y is `colourAt(x, y)`.
async function writePicture(file, width, height, colourAt) {
  const rows = Buffer.alloc(height * (width * 3 + 1));
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) rows.set(colourAt(x, y), y * (width * 3 + 1) + 1 + x * 3);
  }
  const chunk = (type, body) => {
    const head = Buffer.alloc(8);
    head.writeUInt32BE(body.length);
    head.write(type, 4, "latin1");
    const tail = Buffer.alloc(4);
    tail.writeUInt32BE(crc32(Buffer.concat([head.subarray(4), body])));
    return Buffer.concat([head, body, tail]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header.set([8, 2, 0, 0, 0], 8);
  const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  await writeFile(file, Buffer.concat([signature, chunk("IHDR", header), chunk("IDAT", deflateSync(rows)), chunk("IEND", Buffer.alloc(0))]));
}

// Writes an H.264 mp4 at `fps` whose frames are solid `colours`, each held for one second.
function writeVideo(file, fps, colours) {
  return new Promise((resolve, reject) => {
    const script = join(HERE, "colours.swift");
    execFile("swift", ["-suppress-warnings", script, file, "120", "260", String(fps), ...colours.map(hex)], (error, _, stderr) => {
      if (error) reject(new Error(`cannot write the test video: ${stderr}`));
      else resolve();
    });
  });
}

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

describe("phone", () => {
  let cache;
  let video;
  before(async () => {
    cache = await temporary();
    video = join(cache, "colours.mp4");
    await writeVideo(video, 10, [RED, GREEN, BLUE]);
  });
  after(async () => {
    await remove(cache);
  });

  const format = { size: [160, 240], fps: 10 };
  const draft = { draft: true };

  test("shows a screenshot on its screen at rest", async () => {
    // Given
    const screenshot = join(cache, "blue.png");
    await writePicture(screenshot, 120, 260, () => BLUE);

    // When
    const drawn = await draw({ scene: "phone", duration: 0.1, args: { media: screenshot, move: "still" }, quality: draft }, cache, [], format);

    // Then
    near(pixel(await frame(drawn, 0), 80, 130), [...BLUE, 255], 10, "the picture's centre");
  });

  test("shows the crop of its media", async () => {
    // Given: red on the left half, green on the right
    const screenshot = join(cache, "halves.png");
    await writePicture(screenshot, 200, 100, (x) => (x < 100 ? RED : GREEN));
    const request = (crop) => ({ scene: "phone", duration: 0.1, args: { media: screenshot, move: "still", crop }, quality: draft });

    // When
    const left = await draw(request([0, 0, 100, 100]), cache, [], format);
    const right = await draw(request([100, 0, 100, 100]), cache, [], format);

    // Then
    near(pixel(await frame(left, 0), 80, 120), [...RED, 255], 10, "the left crop");
    near(pixel(await frame(right, 0), 80, 120), [...GREEN, 255], 10, "the right crop");
  });

  test("draws nothing outside the phone", async () => {
    // When: at rest the phone is 0.8 of the height, 192 of 240 pixels, and 0.715 / 1.496 as wide
    const drawn = await draw({ scene: "phone", duration: 0.1, args: { move: "still" }, quality: { blur: 1 } }, cache, [], format);

    // Then: its front stands a little nearer than the plane the fit is measured on, so the box has a margin
    const image = await frame(drawn, 0);
    const half = [(192 * 0.715) / 1.496 / 2 + 3, 192 / 2 + 3];
    let outside = 0;
    for (let y = 0; y < image.height; y++) {
      for (let x = 0; x < image.width; x++) {
        const inBox = Math.abs(x + 0.5 - 80) < half[0] && Math.abs(y + 0.5 - 120) < half[1];
        if (!inBox && pixel(image, x, y)[3] > 0) outside++;
      }
    }
    assert.equal(outside, 0);
    assert.equal(pixel(image, 80, 120)[3], 255);
    assert.equal(pixel(image, 80, 120 - 90)[3], 255);
    assert.equal(pixel(image, 80, 120 - 100)[3], 0);
  });

  test("shows the recording at in + frame time × speed", async () => {
    // When: frame f shows the recording at 0.55 + 0.2 f seconds
    const drawn = await draw(
      { scene: "phone", duration: 0.9, args: { media: video, in: 0.55, speed: 2, move: "still" }, quality: draft },
      cache,
      [],
      format,
    );

    // Then: red for its first second, green for its second, blue for its third
    const shown = async (index) => {
      const colour = pixel(await frame(drawn, index), 80, 120);
      near(colour, [...nearest(colour, [RED, GREEN, BLUE]), 255], 40, `frame ${index}`);
      return nearest(colour, [RED, GREEN, BLUE]);
    };
    assert.deepEqual(await shown(0), RED, "frame 0 at 0.55 s");
    assert.deepEqual(await shown(4), GREEN, "frame 4 at 1.35 s");
    assert.deepEqual(await shown(8), BLUE, "frame 8 at 2.15 s");
  });

  test("moves the recording with the frame's time alone, not its blur samples", async () => {
    // When: frame 2 shows 0.95 s, and its samples, 1/30 s either side, would show 0.88 s and 1.02 s
    const drawn = await draw(
      { scene: "phone", duration: 0.3, args: { media: video, in: 0.55, speed: 2, move: "still" }, quality: { supersample: 1, blur: 3, shutter: 1 } },
      cache,
      [],
      format,
    );

    // Then: it is the red of frame 0, unmixed with green
    near(pixel(await frame(drawn, 2), 80, 120), pixel(await frame(drawn, 0), 80, 120), 3, "frame 2");
  });

  test("its finish colours its back and frame", async () => {
    // Given: the back turned to the camera, and the side
    const request = (finish, ry) => ({ scene: "phone", duration: 0.1, args: { finish, keys: [{ at: 0, ry }] }, quality: draft });
    const sample = async (finish, ry, x, y) => pixel(await frame(await draw(request(finish, ry), cache, [], format), 0), x, y);
    const brightness = (colour) => colour[0] + colour[1] + colour[2];

    // When
    const back = { black: await sample("black", 180, 80, 180), white: await sample("white", 180, 80, 180), red: await sample("#d02020", 180, 80, 180) };
    const side = { black: await sample("black", 90, 80, 150), white: await sample("white", 90, 80, 150), red: await sample("#d02020", 90, 80, 150) };

    // Then
    for (const [part, colours] of Object.entries({ back, side })) {
      assert.ok(brightness(colours.white) > brightness(colours.black) + 60, `${part}: white ${colours.white}, black ${colours.black}`);
      assert.ok(colours.red[0] > colours.red[1] + 30 && colours.red[0] > colours.red[2] + 30, `${part}: red ${colours.red}`);
    }
  });

  test("draws the same bytes in any split of its frames", async () => {
    const request = { scene: "phone", duration: 2.4, args: { media: video, in: 0.2 }, quality: { blur: 2 } };
    const small = { size: [90, 120], fps: 30 };
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"], small);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"], small);
    for (let index = 0; index < whole.files.length; index++) {
      assert.equal(await digest(split.directory, split.files[index]), await digest(whole.directory, whole.files[index]), whole.files[index]);
    }
  });

  test("stops on a screenshot it cannot decode", async () => {
    const screenshot = join(cache, "broken.png");
    await writeFile(screenshot, "not a picture");
    const result = await run(documentOf({ scene: "phone", duration: 0.1, args: { media: screenshot }, quality: draft }, format), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the scene "phone" failed: media: cannot decode the image \/a\/\d+\/broken\.png/);
  });

  for (const [args, message] of [
    [{ move: "spin" }, /move: expected one of hero, turn, orbit, float, tilt, still, found "spin"/],
    [{ finish: "chrome" }, /finish: "chrome" is neither a theme colour \(accent, background, shadow, text\) nor a CSS colour/],
    [{ keys: [{ at: 0, spin: 3 }] }, /keys\[0\]: unknown key "spin"/],
    [{ keys: [{ at: 0, ry: 3, ease: "wobble" }] }, /keys\[0\]\.ease: no curve is named "wobble"/],
    [{ media: "screen.gif" }, /media: expected a \.png, \.jpg, \.mp4, \.mov or \.webm file, found "screen\.gif"/],
    [{ crop: [0, 0, 0, 10] }, /crop: expected \[x, y, width, height\]/],
    [{ island: "yes" }, /island: expected true or false, found "yes"/],
    [{ studio: "dim" }, /studio: expected dark, bright or the absolute path of an \.hdr file, found "dim"/],
    [{ studio: "room.hdr" }, /studio: expected dark, bright or the absolute path of an \.hdr file, found "room\.hdr"/],
    [{ media: "screen.png" }, /media: expected an absolute path, found "screen\.png"/],
    [{ media: "shots/50%.png" }, /media: expected an absolute path, found "shots\/50%\.png"/],
    [{ fit: 0 }, /fit: expected a number above 0, found 0/],
  ]) {
    test(`stops on ${JSON.stringify(args)}`, async () => {
      const result = await run(documentOf({ scene: "phone", duration: 0.1, args, quality: draft }, format), ["--cache", cache]);
      assert.equal(result.code, 1);
      assert.match(result.stderr, /the scene "phone" failed: /);
      assert.match(result.stderr, message);
    });
  }
});
