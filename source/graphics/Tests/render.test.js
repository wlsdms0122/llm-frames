import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile, readdir } from "node:fs/promises";
import { request as get } from "node:http";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { serve } from "../../../packs/graphics/tools/render/lib/server.js";
import { TOOL, covered, documentOf, draw, pixel, png, remove, run, temporary } from "./support.js";

async function digests({ directory, files }) {
  return Promise.all(files.map(async (file) => createHash("sha256").update(await readFile(join(directory, file))).digest("hex")));
}

describe("render", () => {
  let cache;
  before(async () => {
    cache = await temporary();
  });
  after(async () => {
    await remove(cache);
  });

  test("draws a frame for each 1/fps of the duration into an image sequence", async () => {
    // When
    const result = await run(documentOf({ scene: "sweep", duration: 0.5 }), ["--cache", cache]);

    // Then
    assert.equal(result.code, 0, result.stderr);
    const media = JSON.parse(result.stdout).storyline[0].media;
    assert.equal(media.kind, "imageSequence");
    assert.equal(media.fps, 30);
    const { files } = await draw({ scene: "sweep", duration: 0.5 }, cache);
    assert.equal(files.length, 15);
    const image = await png(join(media.directory, files[0]));
    assert.deepEqual([image.width, image.height, image.channels], [320, 180, 4]);
  });

  test("draws the same bytes twice, and in any split of its frames", async () => {
    // Given
    const request = { scene: "sweep", duration: 1.4, args: { kind: "bars" } };

    // When
    const whole = await draw(request, join(cache, "whole"), ["--pages", "1"]);
    const again = await draw(request, join(cache, "again"), ["--pages", "1"]);
    const split = await draw(request, join(cache, "split"), ["--pages", "4"]);

    // Then
    const expected = await digests(whole);
    assert.deepEqual(await digests(again), expected);
    assert.deepEqual(await digests(split), expected);
  });

  test("finds a drawn request in the cache instead of drawing it again", async () => {
    // Given
    const request = { scene: "sweep", duration: 0.3 };
    await draw(request, cache);

    // When
    const sut = await draw(request, cache);

    // Then
    assert.match(sut.stderr, /found in/);
  });

  test("averages premultiplied samples, so a soft edge over white has no dark fringe", async () => {
    // Given: a white wipe moving under motion blur over a transparent picture
    const request = { scene: "sweep", duration: 1, args: { colors: ["#FFFFFF"], kind: "stripes" }, quality: { blur: 8 } };

    // When
    const { directory, files } = await draw(request, cache);

    // Then: every pixel, composited over white, stays white
    for (const file of files) {
      const image = await png(join(directory, file));
      for (let at = 0; at < image.data.length; at += 4) {
        const alpha = image.data[at + 3] / 255;
        const over = image.data[at] * alpha + 255 * (1 - alpha);
        assert.ok(over > 253, `${file}: a pixel over white is ${over}`);
      }
    }
  });

  test("leaves a request for another tool as written", async () => {
    // Given
    const document = { kind: "sequence", format: { size: [320, 180], fps: 30 }, storyline: [{ kind: "media", media: { tool: "text/counter", to: 3 } }] };

    // When
    const result = await run(document, ["--cache", cache]);

    // Then
    assert.equal(result.code, 0, result.stderr);
    assert.deepEqual(JSON.parse(result.stdout), document);
  });

  test("stops on an unknown scene, naming the scenes", async () => {
    const result = await run(documentOf({ scene: "sweeep", duration: 1 }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /graphics\/render: storyline\[0\]\.media\.scene: unknown scene "sweeep"\. The scenes are .*sweep/);
  });

  test("stops on an argument the scene does not take", async () => {
    const result = await run(documentOf({ scene: "sweep", duration: 1, args: { colour: "#fff" } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /storyline\[0\]\.media\.args: unknown key "colour"/);
  });

  test("stops on a quality out of range", async () => {
    const result = await run(documentOf({ scene: "sweep", duration: 1, quality: { blur: 0 } }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /quality\.blur: expected a whole number from 1 to 32/);
  });

  test("stops on a request without a size where its sequence gives none", async () => {
    const result = await run(documentOf({ scene: "sweep", duration: 1 }, { fps: 30 }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the picture's size is the request's "size"/);
  });

  test("sweep covers every pixel with its last colour at the middle and nothing at its ends", async () => {
    // When
    const { directory, files } = await draw({ scene: "sweep", duration: 1, quality: { blur: 1 } }, cache);

    // Then
    const first = await png(join(directory, files[0]));
    const middle = await png(join(directory, files[15]));
    const last = await png(join(directory, files[29]));
    assert.equal(covered(first), 0);
    assert.equal(covered(last), 0);
    for (let y = 0; y < middle.height; y++) {
      for (let x = 0; x < middle.width; x++) assert.deepEqual(pixel(middle, x, y), [0x19, 0x1f, 0x28, 255]);
    }
  });
  test("runs a scene over its frames, so durations of the same frames draw the same picture", async () => {
    // Given
    const drawn = await draw({ scene: "sweep", duration: 1 }, cache);

    // When
    const sut = await draw({ scene: "sweep", duration: 1.01 }, cache);

    // Then
    assert.equal(sut.directory, drawn.directory);
    assert.match(sut.stderr, /found in/);
  });

  test("lists every scene in its help", async () => {
    const result = await run({}, ["--help"]);
    assert.equal(result.code, 0, result.stderr);
    const scenes = (await readdir(join(TOOL, "page", "scenes"))).map((file) => file.slice(0, -3)).sort();
    assert.match(result.stdout, new RegExp(`scene to draw: ${scenes.join(", ")}\\n`));
  });

  test("stops on a picture wider than the GPU draws at its supersample", async () => {
    const request = { scene: "sweep", duration: 0.1, size: [5000, 8], quality: { supersample: 4, blur: 1 } };
    const result = await run(documentOf(request), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the scene "sweep" failed: at frame 0: the picture 5000 x 8 at supersample 4 is wider than the GPU draws/);
  });

  test("sweep of an odd frame count covers both frames either side of its middle", async () => {
    // When
    const { directory, files } = await draw({ scene: "sweep", duration: 0.5, args: { colors: ["#880088"], ease: "linear" } }, cache);

    // Then
    for (const index of [7, 8]) {
      const frame = await png(join(directory, files[index]));
      for (let y = 0; y < frame.height; y++) {
        for (let x = 0; x < frame.width; x++) assert.deepEqual(pixel(frame, x, y), [0x88, 0x00, 0x88, 255], `frame ${index}`);
      }
    }
  });

  test("stops on a sweep of one frame", async () => {
    const result = await run(documentOf({ scene: "sweep", duration: 0.01 }), ["--cache", cache]);
    assert.equal(result.code, 1);
    assert.match(result.stderr, /the scene "sweep" failed: duration: the layers cannot come in and cover the middle within its frames \(1\)/);
  });

  test("sweep with many colours and motion blur covers every pixel with its last colour at the middle", async () => {
    // When
    const colors = ["#ff0000", "#ff8800", "#ffff00", "#00ff00", "#0000ff", "#440088", "#880088"];
    const { directory, files } = await draw({ scene: "sweep", duration: 1, args: { kind: "stripes", colors } }, cache);

    // Then
    const middle = await png(join(directory, files[15]));
    for (let y = 0; y < middle.height; y++) {
      for (let x = 0; x < middle.width; x++) assert.deepEqual(pixel(middle, x, y), [0x88, 0x00, 0x88, 255]);
    }
  });
});

describe("serve", () => {
  let server;
  before(async () => {
    server = await serve({ page: TOOL, vendor: TOOL, mounts: [] });
  });
  after(async () => {
    await server.close();
  });

  function fetched(host) {
    const { port } = new URL(server.origin);
    return new Promise((resolve, reject) => {
      const request = get({ host: "127.0.0.1", port, path: "/p/README.md", headers: { host } }, (response) => {
        response.resume();
        resolve(response);
      });
      request.on("error", reject);
      request.end();
    });
  }

  test("answers a request addressed to its own host, without letting other sites read it", async () => {
    const response = await fetched(new URL(server.origin).host);
    assert.equal(response.statusCode, 200);
    assert.equal(response.headers["access-control-allow-origin"], undefined);
  });

  test("refuses a request addressed to another host", async () => {
    const response = await fetched("example.com");
    assert.equal(response.statusCode, 403);
  });
});
