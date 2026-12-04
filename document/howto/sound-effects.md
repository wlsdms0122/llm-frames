# Sound effects for motion graphics

The pack `graphics` carries three short sounds in its `media/`, named as any pack media is, by the pack and the file ([PACK.md](../PACK.md#naming)): `graphics/whoosh.wav`, `graphics/pop.wav` and `graphics/tick.wav`. They go under the scenes of [graphics/render](../../packs/graphics/tools/render/README.md): a whoosh under a wipe, a pop where something appears, ticks under a rolling number. Each is a 48 kHz 16-bit stereo WAV that starts and ends at silence, so placed whole it makes no click. A clip that cuts one short gives the cut end a `fadeIn` or `fadeOut`, since frames fades a window's end only then ([FRAMES-13](../../spec/FRAMES-13/SPEC.md)).

| Sound | Length | Peak | What it is | Placed by |
| --- | --- | --- | --- | --- |
| `graphics/whoosh.wav` | 0.8 s | −6 dBFS | noise through a band that rises from 300 Hz to 2.5 kHz and falls to 600 Hz, moving from left to right | its loudest moment, 0.45 s in |
| `graphics/pop.wav` | 0.12 s | −6 dBFS | a sine that falls from 900 to 250 Hz in a few hundredths of a second, with a click of noise at its start | its start |
| `graphics/tick.wav` | 0.03 s | −9 dBFS | a 3.2 kHz click | its start |

The script `packs/graphics/sounds.js` makes them: the numbers in it are the sounds, and running it again writes the same bytes. Install the pack, as `frames install "$PWD/packs/graphics"` does, before a document names them.

## An audio clip

A sound is an audio clip in the sequence's `clips`, or in a storyline clip's `connected` to ride on that clip ([FRAMES-7](../../spec/FRAMES-7/SPEC.md)):

```json
{ "at": 3.55, "kind": "audio", "media": "graphics/whoosh.wav", "volume": 0.6 }
```

- **`at` is a single start**, the sequence second the sound starts, and the clip plays the sound's whole length ([FRAMES-8](../../spec/FRAMES-8/SPEC.md)). Two sounds at the same time, or overlapping, both play.
- **`volume` is a gain**, 1 by default: 0.5 is about 6 dB quieter. It takes keyframes like any audio clip's ([FRAMES-13](../../spec/FRAMES-13/SPEC.md)). Under speech or music, 0.3 to 0.6 keeps the sounds from standing out.
- **`pan`** moves a sound from −1 (left) to 1 (right). On the whoosh, which is stereo, it shifts the balance of its travel and does not reverse it.

frames plays a sound where its `at` says, and neither frames nor `graphics/render` reports when something happens in a scene. The times below come from each scene's arguments, by the timing its section of the [graphics/render README](../../packs/graphics/tools/render/README.md) states, and you compute them: a sound at scene second t of a clip whose window starts at sequence second s goes at s + t.

## A whoosh under a sweep

A `sweep` covers the whole picture at the middle of its duration, so a sweep of duration d placed at [cut − d/2, cut + d/2] hides the cut. The whoosh is loudest 0.45 s after its start, so it goes at cut − 0.45 and peaks as the cover does:

```json
{ "kind": "sequence",
  "format": { "size": [1280, 720], "fps": 30 },
  "storyline": [
    { "kind": "media", "media": "/path/to/a.mp4", "in": 0, "out": 4 },
    { "kind": "media", "media": "/path/to/b.mp4", "in": 0, "out": 4 }
  ],
  "clips": [
    { "at": [3.6, 4.4], "kind": "media", "lane": 2,
      "media": { "tool": "graphics/render", "scene": "sweep", "duration": 0.8 } },
    { "at": 3.55, "kind": "audio", "media": "graphics/whoosh.wav", "volume": 0.6 }
  ] }
```

The cut is at 4, the sweep lasts 0.8 s from 3.6, and the whoosh starts at 4 − 0.45 = 3.55. It moves from left to right as a sweep with the default `"dir": "right"` does. A sweep shorter than the whoosh still lands: the sound starts before the sweep and trails after it.

## Pops on what appears

A pop goes at the moment a thing comes into view.

- **A chart's bars.** Of a `bar` chart of n values, bar i (from 0) starts to grow at `at` + i × (`dur` / n) × 0.55 scene seconds. The bars grow fast at first, so the pop at each start is where the bar is seen to come.
- **`drop` chips.** Chip i (from 0) is let go at `at` + i × `every`, just above the top of the picture, so it comes into view at once. Where it lands is up to the physics, and nothing reports it: to put a pop on a landing, find the frame with `frames still` and place the pop at its time.
- **A `confetti` burst** throws every piece within 0.04 s of `at`, and the cannons within 0.06 s, so one pop at `at` goes with it.

A chart of four values over a shot, from 5 seconds:

```json
{ "kind": "sequence",
  "format": { "size": [1280, 720], "fps": 30 },
  "storyline": [
    { "kind": "media", "media": "/path/to/talk.mp4", "in": 0, "out": 9 }
  ],
  "clips": [
    { "at": [5, 9], "kind": "media", "lane": 2,
      "media": { "tool": "graphics/render", "scene": "chart",
                 "args": { "data": [42, 58, 51, 73], "at": 0.2, "dur": 1.2 } } },
    { "at": 5.2, "kind": "audio", "media": "graphics/pop.wav", "volume": 0.5 },
    { "at": 5.365, "kind": "audio", "media": "graphics/pop.wav", "volume": 0.5 },
    { "at": 5.53, "kind": "audio", "media": "graphics/pop.wav", "volume": 0.5 },
    { "at": 5.695, "kind": "audio", "media": "graphics/pop.wav", "volume": 0.5 }
  ] }
```

`dur` / n is 1.2 / 4 = 0.3, so the bars start 0.3 × 0.55 = 0.165 s apart, from 5 + 0.2. A row of pops is louder together than one, so each is at 0.5.

## Ticks under a counter

A `counter` tells nothing of when a digit turns, and its last place turns many times a second, so a tick for every turn is neither possible to place nor good to hear. Place ticks at even steps of the value instead. The value at scene second t is `from` + (`to` − `from`) × ease((t − `at`) / `dur`), the curve its `ease` names:

- **With `"ease": "linear"`** the value moves evenly, so N ticks at `at` + k × `dur` / N, k from 1 to N, are N even steps of it.
- **With the default `expoOut`** the value has gone the share y of the way at the share x = −log2(1 − y × (1 − 2^−10)) / 10 of `dur`. For five even steps, x is 0.032, 0.074, 0.132, 0.232 and 1: the ticks come fast and spread out as the number slows, and the last step arrives at the end of `dur`.

The number grows largest 1/12 s after 0.85 of `dur` when `bump` is on, at `at` + 0.85 × `dur` + 1/12, a place for a pop as it lands.

A linear count with six ticks, from 2 seconds:

```json
{ "kind": "sequence",
  "format": { "size": [1280, 720], "fps": 30 },
  "storyline": [
    { "kind": "media", "media": "/path/to/talk.mp4", "in": 0, "out": 6 }
  ],
  "clips": [
    { "at": [2, 5], "kind": "media", "lane": 2,
      "media": { "tool": "graphics/render", "scene": "counter",
                 "args": { "to": 12840, "at": 0.2, "dur": 1.5, "ease": "linear", "bump": false } } },
    { "at": 2.45, "kind": "audio", "media": "graphics/tick.wav", "volume": 0.6 },
    { "at": 2.7, "kind": "audio", "media": "graphics/tick.wav", "volume": 0.6 },
    { "at": 2.95, "kind": "audio", "media": "graphics/tick.wav", "volume": 0.6 },
    { "at": 3.2, "kind": "audio", "media": "graphics/tick.wav", "volume": 0.6 },
    { "at": 3.45, "kind": "audio", "media": "graphics/tick.wav", "volume": 0.6 },
    { "at": 3.7, "kind": "audio", "media": "graphics/tick.wav", "volume": 0.6 }
  ] }
```

`dur` / 6 is 0.25, so the ticks are at 2 + 0.2 + k × 0.25, and the sixth falls as the count reaches 12,840.

## Rendering

The requests are filled before the render, and the sounds need nothing filled:

```sh
frames graphics/render /path/to/work/chart.json | frames render - -o /path/to/out/chart.mp4
```

Check where the sounds fall in the result with `frames timeline`, which lists every clip with its window, or by listening to the render.
