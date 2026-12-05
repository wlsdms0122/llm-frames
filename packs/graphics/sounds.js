#!/usr/bin/env node
// Writes the sound effects of this pack as 48 kHz 16-bit stereo WAV files, into media/ beside this script or into the
// directory given:
//
//   node packs/graphics/sounds.js [<directory>]
//
// Each sound is a fixed recipe of seeded noise, sines, filters and envelopes, so running this again writes the same
// bytes. The numbers are the sounds.
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const RATE = 48000;
const MEDIA = join(dirname(fileURLToPath(import.meta.url)), "media");
// The fade in and out every sound gets at its ends, in seconds, so it starts and ends at silence.
const EDGE = 0.002;

// A seeded generator of numbers in [-1, 1) (mulberry32).
function noise(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return (((t ^ (t >>> 14)) >>> 0) / 4294967296) * 2 - 1;
  };
}

// A state-variable band-pass whose centre may change on every sample, its gain 1 at the centre.
function bandPass(q) {
  let first = 0;
  let second = 0;
  return (input, centre) => {
    const g = Math.tan((Math.PI * centre) / RATE);
    const k = 1 / q;
    const a1 = 1 / (1 + g * (g + k));
    const v3 = input - second;
    const v1 = a1 * first + g * a1 * v3;
    const v2 = second + g * a1 * first + g * g * a1 * v3;
    first = 2 * v1 - first;
    second = 2 * v2 - second;
    return k * v1;
  };
}

// A one-pole high-pass at `cutoff` hertz.
function highPass(cutoff) {
  const a = 1 / (1 + (2 * Math.PI * cutoff) / RATE);
  let lastInput = 0;
  let lastOutput = 0;
  return (input) => {
    lastOutput = a * (lastOutput + input - lastInput);
    lastInput = input;
    return lastOutput;
  };
}

const smooth = (x) => x * x * (3 - 2 * x);

// From `from` to `to` hertz along `share` from 0 to 1, evenly in pitch.
const glide = (from, to, share) => from * (to / from) ** smooth(share);

// 0.8 s of noise through a band-pass whose centre rises from 300 Hz to 2.5 kHz at `loudest`, the loudest moment the
// docs state, and falls to 600 Hz, moving from left to right.
function whoosh() {
  const length = 0.8;
  const loudest = 0.45;
  const random = noise(0x5eed01);
  const filters = [bandPass(1.1), bandPass(1.1)];
  const frames = Math.round(length * RATE);
  const left = new Float64Array(frames);
  const right = new Float64Array(frames);
  for (let i = 0; i < frames; i++) {
    const t = i / RATE;
    const rising = t < loudest;
    const share = rising ? t / loudest : (t - loudest) / (length - loudest);
    const centre = rising ? glide(300, 2500, share) : glide(2500, 600, share);
    const level = rising ? share ** 2.5 : (1 - share) ** 1.6;
    const sound = level * filters[1](filters[0](random(), centre), centre);
    const angle = ((smooth(t / length) * 1.6 - 0.8 + 1) * Math.PI) / 4;
    left[i] = sound * Math.cos(angle);
    right[i] = sound * Math.sin(angle);
  }
  return [left, right];
}

// 0.12 s: a sine falling from 900 to 250 Hz, in over 2 ms and decaying fast, with a click of high noise at its start.
function pop() {
  const random = noise(0x5eed02);
  const air = highPass(3000);
  const frames = Math.round(0.12 * RATE);
  const sound = new Float64Array(frames);
  let phase = 0;
  for (let i = 0; i < frames; i++) {
    const t = i / RATE;
    phase += (2 * Math.PI * (250 + 650 * Math.exp(-t / 0.018))) / RATE;
    const level = t < 0.002 ? t / 0.002 : Math.exp(-(t - 0.002) / 0.028);
    sound[i] = level * Math.sin(phase) + 0.25 * Math.exp(-t / 0.003) * air(random());
  }
  return [sound, sound];
}

// 0.03 s: a 3.2 kHz sine burst decaying over 5 ms with high-passed noise under it.
function tick() {
  const random = noise(0x5eed03);
  const air = highPass(5000);
  const frames = Math.round(0.03 * RATE);
  const sound = new Float64Array(frames);
  for (let i = 0; i < frames; i++) {
    const t = i / RATE;
    const level = Math.min(1, t / 0.0004) * Math.exp(-t / 0.005);
    sound[i] = level * (Math.sin(2 * Math.PI * 3200 * t) + 0.35 * air(random()));
  }
  return [sound, sound];
}

// The channels with their mean taken out, faded in and out over EDGE, and scaled so the largest sample is at `peak`
// dBFS.
function finished(channels, peak) {
  const edge = Math.round(EDGE * RATE);
  const out = channels.map((channel) => {
    const mean = channel.reduce((sum, value) => sum + value, 0) / channel.length;
    const result = channel.map((value) => value - mean);
    for (let i = 0; i < edge; i++) {
      const gain = 0.5 - 0.5 * Math.cos((Math.PI * i) / edge);
      result[i] *= gain;
      result[result.length - 1 - i] *= gain;
    }
    return result;
  });
  const largest = Math.max(...out.map((channel) => channel.reduce((most, value) => Math.max(most, Math.abs(value)), 0)));
  const scale = 10 ** (peak / 20) / largest;
  return out.map((channel) => channel.map((value) => value * scale));
}

function wav([left, right]) {
  const data = Buffer.alloc(left.length * 4);
  for (let i = 0; i < left.length; i++) {
    data.writeInt16LE(Math.round(left[i] * 32767), i * 4);
    data.writeInt16LE(Math.round(right[i] * 32767), i * 4 + 2);
  }
  const header = Buffer.alloc(44);
  header.write("RIFF", 0, "latin1");
  header.writeUInt32LE(36 + data.length, 4);
  header.write("WAVEfmt ", 8, "latin1");
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(2, 22);
  header.writeUInt32LE(RATE, 24);
  header.writeUInt32LE(RATE * 4, 28);
  header.writeUInt16LE(4, 32);
  header.writeUInt16LE(16, 34);
  header.write("data", 36, "latin1");
  header.writeUInt32LE(data.length, 40);
  return Buffer.concat([header, data]);
}

// Each sound with the level of its largest sample in dBFS.
const SOUNDS = { whoosh: [whoosh, -6], pop: [pop, -6], tick: [tick, -9] };

const directory = process.argv[2] ?? MEDIA;
mkdirSync(directory, { recursive: true });
for (const [name, [make, peak]] of Object.entries(SOUNDS)) {
  const file = join(directory, `${name}.wav`);
  writeFileSync(file, wav(finished(make(), peak)));
  console.log(file);
}
