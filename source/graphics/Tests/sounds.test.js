import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { after, before, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { remove, temporary } from "./support.js";

const PACK = join(dirname(fileURLToPath(import.meta.url)), "../../../packs/graphics");
// Each sound's length in seconds and the level of its largest sample in dBFS, as the docs state them.
const SOUNDS = { whoosh: { length: 0.8, peak: -6 }, pop: { length: 0.12, peak: -6 }, tick: { length: 0.03, peak: -9 } };
// The whoosh's loudest moment, in seconds.
const LOUDEST = 0.45;

// The format and samples of a WAV file: {format, channels, rate, bits, left, right}.
function parse(bytes) {
  assert.equal(bytes.toString("latin1", 0, 4), "RIFF");
  assert.equal(bytes.toString("latin1", 8, 12), "WAVE");
  const wav = {};
  for (let offset = 12; offset < bytes.length; ) {
    const type = bytes.toString("latin1", offset, offset + 4);
    const length = bytes.readUInt32LE(offset + 4);
    const body = bytes.subarray(offset + 8, offset + 8 + length);
    if (type === "fmt ") {
      wav.format = body.readUInt16LE(0);
      wav.channels = body.readUInt16LE(2);
      wav.rate = body.readUInt32LE(4);
      wav.bits = body.readUInt16LE(14);
    } else if (type === "data") {
      wav.left = [];
      wav.right = [];
      for (let at = 0; at + 4 <= body.length; at += 4) {
        wav.left.push(body.readInt16LE(at));
        wav.right.push(body.readInt16LE(at + 2));
      }
    }
    offset += 8 + length + (length % 2);
  }
  return wav;
}

function write(directory) {
  return new Promise((resolve, reject) => {
    execFile(process.execPath, [join(PACK, "sounds.js"), directory], (error, _, stderr) => (error ? reject(new Error(stderr)) : resolve()));
  });
}

describe("sounds", () => {
  let directory;
  before(async () => {
    directory = await temporary();
    await write(directory);
  });
  after(async () => {
    await remove(directory);
  });

  test("sounds.js writes the bytes of the pack's media", async () => {
    for (const name of Object.keys(SOUNDS)) {
      const written = await readFile(join(directory, `${name}.wav`));
      const committed = await readFile(join(PACK, "media", `${name}.wav`));
      assert.ok(written.equals(committed), `${name}.wav differs from what sounds.js writes`);
    }
  });

  for (const [name, { length, peak }] of Object.entries(SOUNDS)) {
    test(`${name} is ${length} s of 48 kHz 16-bit stereo PCM peaking at ${peak} dBFS, silent at both ends`, async () => {
      // When
      const sut = parse(await readFile(join(PACK, "media", `${name}.wav`)));

      // Then
      assert.deepEqual([sut.format, sut.channels, sut.rate, sut.bits], [1, 2, 48000, 16]);
      assert.equal(sut.left.length, Math.round(length * 48000));
      const samples = [...sut.left, ...sut.right];
      const largest = Math.max(...samples.map(Math.abs));
      assert.ok(largest < 32767, `${name}: a sample is at full scale`);
      const level = 20 * Math.log10(largest / 32768);
      assert.ok(Math.abs(level - peak) < 0.1, `${name}: peaks at ${level.toFixed(2)} dBFS`);
      for (const channel of [sut.left, sut.right]) {
        assert.ok(Math.abs(channel[0]) <= 8 && Math.abs(channel.at(-1)) <= 8, `${name}: starts at ${channel[0]}, ends at ${channel.at(-1)}`);
        const mean = channel.reduce((sum, value) => sum + value, 0) / channel.length;
        assert.ok(Math.abs(mean) < 0.001 * largest, `${name}: a DC offset of ${mean}`);
      }
    });
  }

  test("whoosh is loudest over the 50 ms around its stated moment", async () => {
    // Given
    const { left, right } = parse(await readFile(join(PACK, "media", "whoosh.wav")));
    const window = 0.05 * 48000;

    // When: the centre of the 50 ms window of most energy over both channels, in steps of 1 ms
    let most = -1;
    let sut = 0;
    for (let start = 0; start + window <= left.length; start += 48) {
      let energy = 0;
      for (let at = start; at < start + window; at++) energy += left[at] ** 2 + right[at] ** 2;
      if (energy > most) {
        most = energy;
        sut = (start + window / 2) / 48000;
      }
    }

    // Then
    assert.ok(Math.abs(sut - LOUDEST) <= 0.02, `loudest at ${sut} s`);
  });

  test("whoosh moves from left to right", async () => {
    // Given
    const { left, right } = parse(await readFile(join(PACK, "media", "whoosh.wav")));
    const energy = (channel, from, to) => channel.slice(from * 48000, to * 48000).reduce((sum, value) => sum + value ** 2, 0);

    // Then
    assert.ok(energy(left, 0.1, 0.3) > 2 * energy(right, 0.1, 0.3));
    assert.ok(energy(right, 0.55, 0.75) > 2 * energy(left, 0.55, 0.75));
  });
});
