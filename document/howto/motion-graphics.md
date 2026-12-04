# Motion graphics

frames draws titles, shapes and their keyframes and animations. A graphic beyond them (an animated logo, a chart that draws itself, a lower third laid out with CSS) is made somewhere else and brought in as media ([FRAMES-25](../../spec/FRAMES-25/SPEC.md)). A web page is a convenient place to make one: lay it out in HTML and CSS or draw it on a canvas, render it frame by frame to PNG files with a transparent background in a headless browser, and bring the folder in as `{"kind": "imageSequence", "directory": ...}` media ([FRAMES-3](../../spec/FRAMES-3/SPEC.md)).

The pack `graphics` does this for a set of scenes (a wipe, confetti, a backdrop, a rolling number, a chart or a donut, icons that change into one another, kinetic type, falling chips, a phone or a glTF model in a studio, a desktop or browser window showing a screenshot or a recording, a Lottie animation): a media written as `{"tool": "graphics/render", "scene": "chart", "duration": 4, "args": {...}}` is filled by `graphics/render` with the image sequence it draws, with supersampling and motion blur ([graphics/render](../../packs/graphics/tools/render/README.md)). A scene of your own is a JavaScript module that `graphics/render` draws the same way when a request names its absolute path. The steps below make a lower third that way.

## What frames expects

- **A folder of PNG files.** frames takes every image file in the folder, in natural order (`2.png` before `10.png`), and they are all of one format, so keep no other image in it. A TIFF or an OpenEXR sequence from a renderer comes in the same way. Naming frames `0000.png`, `0001.png`, ... keeps them in order in any file browser too.
- **The rate in the media.** `{"kind": "imageSequence", "directory": "/path/to/frames", "fps": 30}` plays frame `n` at media second `n / 30`. Render at the document's `fps`, so each frame lands on one output frame. `graphics/render` draws at it unless the request gives an `fps`. An image sequence plays like a video and takes `in`, `out`, `speed` and `timeRemap`.
- **Alpha.** PNG keeps its alpha, so whatever the page leaves transparent shows the picture below.
- **The output size.** A media clip without `width` or `height` is fitted to the frame. `graphics/render` makes the page the size of the document's `format.size` unless the request gives a `size`. Draw the graphic where it should sit, and it lands there with no placing.
- **The last frame holds.** When a clip's window is longer than its media, the last frame stays on screen. Render only the entrance, and let `at` say how long the graphic stays.

## 1. Write the scene

A scene module exports what it is and the function that sets it up, which gives the function that draws one moment ([graphics/render](../../packs/graphics/tools/render/README.md#your-own-scene)). This one is a `dom` scene: it lays out a bar with CSS, and the tool takes a screenshot of the page at each frame's time.

```js
// /path/to/lower-third/lower-third.js
export const kind = "dom";
export const quality = { supersample: 1, blur: 3 };
export const defaults = { title: "Checkout, fixed", note: "The total now includes shipping", color: "#2563eb" };

const STYLE = `
  .bar { position: absolute; left: 64px; bottom: 96px; padding: 18px 28px;
         background: var(--color); color: white; font: 600 40px -apple-system, sans-serif;
         border-radius: 12px; animation: in 0.6s cubic-bezier(0.2, 0.8, 0.2, 1) both; }
  .bar small { display: block; font-weight: 400; font-size: 24px; opacity: 0.85;
               animation: fade 0.4s 0.4s both; }
  @keyframes in { from { transform: translateX(-120%); } to { transform: none; } }
  @keyframes fade { from { opacity: 0; } }
`;

export default async function lowerThird({ root, args }) {
  const { title, note, color } = { ...defaults, ...args };
  const style = document.createElement("style");
  style.textContent = STYLE;
  document.head.append(style);
  const bar = document.createElement("div");
  bar.className = "bar";
  bar.style.setProperty("--color", color);
  const small = document.createElement("small");
  small.textContent = note;
  bar.append(title, small);
  root.append(bar);
  return () => {};
}
```

- The page's clock is the frame's time. Every CSS animation and transition, and every Web Animation, is held at it, so this scene's draw function has nothing to do. `requestAnimationFrame`, `Date` and `performance.now()` follow the clock too. A timer runs on real time, so motion it would drive is computed from the draw function's `time` instead.
- `root` is the picture, the size of the document's `format.size` unless the request gives a `size`, and its background is transparent, so the PNG keeps the alpha of whatever the scene leaves empty.
- `defaults` names the arguments a request may give. A key it does not name stops, and a value of another type than a string, number or boolean default stops.
- The tool imports the module in Node to read its exports, so the elements are made inside the function, not at the top level.
- `blur: 3` draws three samples a frame over the open shutter, which blurs the slide. A request's `quality` changes it, and `{"draft": true}` draws one.

## 2. Draw the frames

A request for the scene stands where its media will:

```json
{ "kind": "sequence",
  "format": { "size": [1280, 720], "fps": 30 },
  "storyline": [
    { "kind": "media", "media": "/path/to/recording.mp4", "in": 0, "out": 3 }
  ],
  "clips": [
    { "at": [0.5, 3], "kind": "media", "lane": 2,
      "media": { "tool": "graphics/render", "scene": "/path/to/lower-third/lower-third.js", "duration": 1,
                 "args": { "title": "Checkout, fixed", "note": "The total now includes shipping" } } }
  ] }
```

```sh
frames graphics/render /path/to/work/lower-third.json > /path/to/work/lower-third.filled.json
```

```
graphics/render: clips[0].media: /path/to/lower-third/lower-third.js, 30 frames drawn in 2.4 s into /Users/you/Library/Caches/frames-graphics/3f9a0c1d7b2e4a65
```

Thirty frames are one second at 30 fps, enough for this entrance. The tool writes them as `00000.png` to `00029.png` into its cache and replaces the request with `{"kind": "imageSequence", "directory": <that directory>, "fps": 30}`. The same request is found there the next time, and a change to the module or to any file in its folder draws it again.

## 3. Check the material

```sh
frames probe /Users/you/Library/Caches/frames-graphics/3f9a0c1d7b2e4a65
```

```
kind imageSequence
size 1280x720
duration none
fps none
alpha yes
color space srgb, 8 bit
audio none
pages none
```

The folder probes as an image sequence. `alpha yes` says the transparency came through, and the size should be the document's. Duration and rate are `none` because the rate is the one the document writes.

## 4. Bring it in

The filled document holds the image sequence where the request stood:

```json
    { "at": [0.5, 3], "kind": "media", "lane": 2,
      "media": { "kind": "imageSequence", "directory": "/Users/you/Library/Caches/frames-graphics/3f9a0c1d7b2e4a65", "fps": 30 } }
```

```sh
frames timeline /path/to/work/lower-third.filled.json
frames still /path/to/work/lower-third.filled.json --at 0.6,0.9,1.4,2.5 -o /path/to/out/lower-third.png
```

The tool also chains straight into a render: `frames graphics/render /path/to/work/lower-third.json | frames render - -o /path/to/out/lower-third.mp4`.

The bar slides in from 0.5 seconds, the second line fades in after it, and from 1.5 seconds the last frame holds until 3. On a lane above the storyline the graphic covers every storyline clip it spans. To have it ride on one storyline clip instead, put it in that clip's `connected` with `at` on the clip's clip time, and give it `parent` set to the clip's `id` when it should also move with the clip's transform and transitions ([FRAMES-10](../../spec/FRAMES-10/SPEC.md)).

To take it away, either draw the exit in the scene as well and let the frames run out at the end of `at`, or give the clip an exit animation: `"animation": { "entrance": "none", "exit": "frames/fade" }`.

## Notes

- Text in the graphic is pixels to frames. Change the request's `args` or the scene and fill the document again to change it. Words that change from edit to edit are better as frames titles over a graphic that has none, and a graphic used with different words in many edits is better as a template whose words are `text` parameters ([PACK.md](../PACK.md#a-template)).
- A graphic used in many edits belongs in a pack: copy the drawn folder into the pack's `media/` and name it `<pack>/<folder>` as the image sequence's `directory`, so the pack carries it ([PACK.md](../PACK.md)).
- A scene that takes `font` is given the theme's font list, and `graphics/render` loads into the page the faces of the pack fonts that list is set in, so the graphic and the titles match ([Shared arguments](../../packs/graphics/tools/render/README.md#shared-arguments), Font). Any other family is drawn from the fonts installed on the machine.
- The pack `graphics` carries a whoosh, a pop and a tick to go under its scenes. [Sound effects for motion graphics](sound-effects.md) shows where each goes against a sweep, a chart, falling chips, confetti and a counter.
