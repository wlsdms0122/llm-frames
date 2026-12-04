import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { promisify } from "node:util";
import { documentOf, draw, png, remove, run, temporary } from "./support.js";

const LARGE = { size: [640, 360], fps: 30 };
const LONGEST_RUN = 8;

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

// The pixels of a JPEG frame, decoded to PNG by macOS's sips into `scratch`.
async function jpeg(file, scratch) {
  const decoded = join(scratch, "decoded.png");
  await promisify(execFile)("sips", ["-s", "format", "png", file, "--out", decoded]);
  return png(decoded);
}

// The longest run of equal neighbouring values along any row of any channel: a gradient bands into runs as long
// as the picture's width over the levels it spans.
function longestRun(image) {
  let longest = 0;
  for (let y = 0; y < image.height; y++) {
    for (let channel = 0; channel < image.channels; channel++) {
      let length = 1;
      for (let x = 1; x < image.width; x++) {
        const at = (y * image.width + x) * image.channels + channel;
        length = image.data[at] === image.data[at - image.channels] ? length + 1 : 1;
        longest = Math.max(longest, length);
      }
    }
  }
  return longest;
}

describe("backdrop", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("writes opaque frames as JPEG", async () => {
    // When
    const { directory, files } = await draw({ scene: "backdrop", duration: 0.5 }, cache);

    // Then
    assert.equal(files.length, 15);
    assert.ok(files.every((file) => file.endsWith(".jpg")), files.join(", "));
    const image = await jpeg(join(directory, files[0]), cache);
    assert.deepEqual([image.width, image.height, image.channels], [320, 180, 3]);
  });

  test("its gradients do not band once encoded in 8 bits", async () => {
    // When
    const grained = await draw({ scene: "backdrop", duration: 0.1 }, cache, [], LARGE);
    const smooth = await draw({ scene: "backdrop", duration: 0.1, args: { grain: 0 } }, cache, [], LARGE);

    // Then: without grain the same gradients band, so the measure sees bands
    assert.ok(longestRun(await jpeg(join(smooth.directory, smooth.files[0]), cache)) > LONGEST_RUN);
    for (const file of grained.files) {
      const longest = longestRun(await jpeg(join(grained.directory, file), cache));
      assert.ok(longest <= LONGEST_RUN, `${file}: a run of ${longest} equal values`);
    }
  });

  test("draws the same bytes in one page and split over four", async () => {
    // Given
    const request = { scene: "backdrop", duration: 1 };

    // When
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"]);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"]);

    // Then
    assert.deepEqual(await digests(split), await digests(whole));
  });

  test("stops on a colour list of other than 2 to 5 colours", async () => {
    const result = await run(documentOf({ scene: "backdrop", duration: 1, args: { colors: ["#DCE8FF"] } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /colors: expected a list of 2 to 5 colours/);
  });
});
