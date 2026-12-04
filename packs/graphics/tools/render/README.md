# graphics/render

Fills each `graphics/render` request of a document with an image sequence it draws: kinetic text, a rolling counter, a chart that draws itself, line icons that change into one another, confetti, falling chips, a transition wipe, a drifting backdrop.

A request stands where media does and names a scene, its duration and its arguments. The tool draws the scene in headless Chrome, frame by frame, into a directory of PNG or JPEG files, and replaces the request with `{"kind": "imageSequence", "directory": <dir>, "fps": <fps>}`. The clip that carries it is one clip, with its own `position`, `scale`, `opacity`, animation and `parent`.

## Running it

```
frames graphics/render [--cache <dir>] [--chrome <path>] [--pages <n>] <document.json | ->
```

It is one Node script in the tool's directory of the pack `graphics`, `packs/graphics/tools/render/`. It needs Node 22 or later and Google Chrome. Its libraries are copied into `tools/render/vendor/` by `source/graphics/build.sh`: run that once, then `frames install "$PWD/packs/graphics"`. It prints the filled document on standard output, so it chains into the next tool or into `render`:

```
frames graphics/render /path/to/edit.json | frames render - -o /path/to/out/edit.mp4
```

| Option | Meaning |
| --- | --- |
| `<document.json \| ->` | the document, an absolute path, or `-` for standard input. It is a sequence document |
| `--cache <dir>` | where drawn sequences are kept and found again, an absolute path. Default `~/Library/Caches/frames-graphics` |
| `--chrome <path>` | the Chrome executable that draws, an absolute path. Default `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome` |
| `--pages <n>` | the browser pages that draw one request at once, each over its own run of frames, a whole number above 0. Default 4. A request gets one page for each 20 frames at most |
| `--help` | prints the usage |

The options frames writes before a tool's name (`--theme`, `--renderer` and the rest) are passed on and skipped. What the tool cannot fill stops with `graphics/render: <place>: <reason>` on standard error and exit code 1, and nothing is printed. A scene that stops on its arguments while it is set up stops with `<place>: the scene "<name>" failed: <reason>`. Each request drawn or found writes one line on standard error with its scene, frame count and directory.

- **A drawn request is not drawn again.** Its frames go into `<cache>/<key>`, the key a hash of the tool's code and library versions, the scene, size, fps, frame count, args, quality, and the size and modification time of each file named in args. A request whose directory exists takes it as it is. Frames are drawn into a partial directory that is renamed when all are written.
- **The frames.** A request has round(`duration` × `fps`) frames, at least 1, named `00000.png`, `00001.png` and on. Frame f is the scene at f / `fps` seconds. An opaque scene (`backdrop`) is written as JPEG at quality 0.95, `00000.jpg` and on. Every other scene is PNG with alpha, transparent where the scene draws nothing.

## The request

```json
{ "kind": "media", "at": [1, 4],
  "media": { "tool": "graphics/render", "scene": "counter", "duration": 3,
             "args": { "to": 12840, "unit": " users", "label": "Sign-ups" } } }
```

| Key | Meaning |
| --- | --- |
| `tool` | `"graphics/render"`. Required |
| `scene` | `sweep`, `confetti`, `backdrop`, `counter`, `chart`, `kinetic`, `morph` or `drop`. Required |
| `duration` | the seconds the scene lasts, above 0. Required |
| `size` | the picture's `[width, height]` in pixels, whole numbers from 1 to 16384. Default: the `format.size` of the sequence the request is in |
| `fps` | the frames a second it is drawn at, above 0. Default: the `format.fps` of the sequence the request is in |
| `args` | the scene's arguments, an object. Each key the scene takes has a default (below). A key it does not take stops, and so does a value of another type than a default that is a number, string or boolean |
| `quality` | `{supersample, blur, shutter, draft}`. Default: the scene's |

| Quality key | Meaning |
| --- | --- |
| `supersample` | the picture is drawn n times wider and higher and averaged down, a whole number from 1 to 4 |
| `blur` | the samples drawn for each frame and averaged, a whole number from 1 to 32. 1 is no motion blur |
| `shutter` | the share of the frame the shutter is open, from 0 to 1. Default 0.5 |
| `draft` | `true` draws with `supersample` 1 and `blur` 1, whatever they are given as. Default `false` |

| Scene | `supersample` | `blur` |
| --- | --- | --- |
| `sweep`, `confetti`, `drop` | 2 | 5 |
| `kinetic`, `morph` | 1 | 3 |
| `counter`, `chart`, `backdrop` | 1 | 1 |

- **A frame is a function of its time and the arguments.** The page runs on a virtual clock that the tool sets, not on real time. Sample i of `blur` N for frame time t is drawn at max(0, t + (`shutter` / `fps`) × ((i + 0.5) / N − 0.5)), so the samples spread over the open shutter centred on the frame. The samples are summed as premultiplied colour in half floats with equal weights and reduced by the supersample scale. So the same request draws the same bytes for any split of its frames into pages.
- **A request stands where media does**: a media clip's or a storyline clip's `media`, at any depth of compound clips written as sequence objects. One anywhere else outside `metadata` is filled the same way, and frames stops on the document if the place takes no media. A request for another tool is left as written.

## Shared arguments

- **Ease.** An `ease` argument is one of `linear`, `in`, `out`, `inOut`, `expoOut`, `expoIn`, `expoInOut`, `quintOut`, `sineInOut`, `backOut`, `spring`. Each takes progress clamped to 0 to 1. `in`, `out` and `inOut` are cubic. `backOut` and `spring` overshoot once and settle.
- **Colours** are CSS colour strings, such as `"#3182F6"` or `"rgba(0, 0, 0, 0.5)"`.
- **Font.** `counter`, `chart`, `kinetic`, `morph` and `drop` take `font`, a CSS font-family list of fonts installed on the system. Default `Pretendard, "Apple SD Gothic Neo", "Helvetica Neue", sans-serif`.
- **Emphasis.** In `kinetic` lines, `**words**` are drawn in `accent` and `==words==` get a marker bar behind them. The marks themselves are not drawn.
- **Files.** A string in `args` that is the absolute path of an existing file is served to the page with the directory it is in, and its size and modification time go into the cache key. For a `.gltf` or `.json` file, the files beside it (4 levels deep, 4000 files at most) go into the key too. The scenes of this version take no file.

### sweep

A wipe of coloured layers that covers the whole picture at the middle of its duration: the layers come in back one first and go out the other side back one last, so a sweep placed at [cut − `duration`/2, cut + `duration`/2] hides the cut.

| Key | Meaning |
| --- | --- |
| `kind` | `bars` (slanted bars), `circle` (a circle that grows, then a hole that grows), `stripes` (horizontal bands, the middle one first) or `split` (two plates that close from top and bottom, then open). Default `bars` |
| `colors` | one layer for each colour, back to front. The last covers the picture at the middle. Default `["#3182F6", "#191F28"]` |
| `dir` | `left` or `right`, the way bars and stripes travel. Default `right` |
| `count` | the bars or stripes. Default 5 for `bars`, 9 for `stripes` |
| `angle` | the slant of the bars in degrees. Default 16 |
| `x`, `y` | the centre of the circle, as shares of width and height. Default 0.5, 0.5 |
| `ease` | the curve each layer comes in and goes out on. Default `expoInOut` |

### confetti

Paper confetti thrown from a point, from the two bottom corners or from above, each piece spinning and flipping on the path of a body under gravity and air drag.

| Key | Meaning |
| --- | --- |
| `mode` | `burst` (from one point), `cannons` (from the two bottom corners) or `rain` (from above). Default `burst` |
| `at` | the seconds the burst or the cannons fire, or the rain starts. Default 0.1 |
| `x`, `y` | the burst point, as shares of width and height. Default 0.5, 0.55 |
| `count` | the pieces, a whole number from 0. Default 160 for `burst`, 220 for `cannons`, 140 for `rain` |
| `colors` | the pieces' colours. Default `["#3182F6", "#5BC0FF", "#FFD23F", "#FF6B9A", "#34C77B", "#8B5CF6"]` |
| `size` | the size of a piece: below 1 a share of the width, else pixels. Default 0.022 |
| `power` | a multiplier of the launch speed. Default 1 |
| `gravity` | a multiplier of gravity, 2.2 × height pixels a second squared. Default 1 |
| `spread` | the burst's cone in degrees, centred on straight up. Default 360 |
| `seed` | the seed of the pieces' colours, shapes, sizes and paths. Default 7 |
| `fade` | the seconds over which all pieces fade out before the end, from 0. 0 cuts them at the end. Default 0.4 |

### backdrop

An opaque background of pale colour blobs drifting slowly over a base colour, with a vignette and a fine grain that changes each frame so gradients do not band.

| Key | Meaning |
| --- | --- |
| `base` | the background colour. Default `"#F2F4F6"` |
| `colors` | 2 to 5 blob colours, each drawn over the ones before. Alpha is dropped. Default `["#DCE8FF", "#FFE3EC", "#E3F7EE"]` |
| `speed` | a multiplier of the drift. Default 1 |
| `spread` | the size of a blob, above 0: 0.3 is tight, 1.2 wide. Default 0.7 |
| `grain` | the strength of the grain, 0 for none. Default 0.035 |
| `vignette` | how much the corners darken, from 0 to 1. Default 0.15 |

### counter

A number whose digits roll like an odometer from `from` to `to`, with an optional prefix, unit and label: a place rolls to its next digit only while the places below it run from 9 to 0, and places above the value are hidden until it reaches them.

| Key | Meaning |
| --- | --- |
| `from`, `to` | the number the roll starts and ends on. A value below 0 is written with "−". Default 0, 1234567 |
| `at` | the seconds the roll starts. Default 0.2 |
| `dur` | the seconds the roll takes, above 0. Default 1.6 |
| `ease` | the curve of the value. Default `expoOut` |
| `prefix` | text before the number in `accent`, such as `"+"` or `"₩"`. Default none |
| `unit` | text after the number in `accent`, at 0.6 em. Default none |
| `label` | a small line above the number, in `labelColor`. Default none |
| `decimals` | the digits after the decimal point, a whole number from 0. Default 0 |
| `comma` | a comma every three digits of the whole part. Default `true` |
| `size` | the number's font size in pixels, above 0. Default 160 |
| `color` | the number's colour. Default `"#191F28"` |
| `accent` | the prefix's and unit's colour. Default `"#3182F6"` |
| `labelColor` | the label's colour. Default `"#6B7684"` |
| `align` | `left`, `center` or `right` in the picture, 40 pixels in from its edges. Default `center` |
| `bump` | the number grows to 1.06 × as it lands and settles back. Default `true` |
| `enter` | the number rises and fades in over the first 0.4 seconds. Default `true` |
| `font` | the font list. Default the shared font |

### chart

A bar or line chart that draws itself, its value labels counting up with it: bars grow one after another, each starting when the one before is about half grown; the line draws from left to right with the area under it, and each dot pops in as the line reaches it.

| Key | Meaning |
| --- | --- |
| `type` | `bar` or `line`. Default `bar` |
| `data` | the values: numbers, labelled 1, 2, 3 and on, or `{"label", "value"}` objects. Default `[42, 58, 51, 73, 66, 94]` |
| `at` | the seconds the drawing starts. Default 0.2 |
| `dur` | the seconds the drawing takes, above 0. Default 1.4 |
| `color` | the bars, the line and its dots. Default `"#3182F6"` |
| `muted` | the bars and dot outlines other than `highlight`, where `highlight` is given. Default `"#D1D6DB"` |
| `highlight` | the index from 0 of the bar or dot to stress: its value is larger and in `color`. Default none |
| `unit` | text after each value. Default none |
| `decimals` | the digits after the decimal point of each value, a whole number from 0. Default 0 |
| `values` | the values above the bars or dots. Default `true` |
| `labels` | the labels under the axis. Default `true` |
| `text` | the labels' and values' colour. Default `"#4E5968"` |
| `radius` | the radius in pixels of the bars' two top corners. Default 14 |
| `pad` | the margin in pixels around the chart. Default 80 |
| `max` | the top of the value axis, above 0. Default 1.15 × the largest value, or 1 where no value is above 0 |
| `font` | the font list. Default the shared font |

### kinetic

Lines of text split into characters or words that come in one after another, with emphasis and marker bars, and go out at the end.

| Key | Meaning |
| --- | --- |
| `lines` | the lines, each a string or `{"text", "size", "color", "weight"}`, which wrap at word boundaries. Default `["**anim** 팩", "움직이는 글자"]` |
| `preset` | how the units come in (below). Default `rise` |
| `start` | the seconds the first line starts. Default 0.15 |
| `gap` | the seconds added between one line's start and the next. Default 0.18 |
| `pace` | a multiplier of every length and delay of the motion. Above 1 is slower. Default 1 |
| `exit` | the units go out over the last 0.55 seconds, where the clip lasts more than 0.9 seconds after all are in. Default `true` |
| `size` | the font size in pixels. Default 120 |
| `weight` | the font weight. Default 800 |
| `font` | the font list. Default the shared font |
| `color` | the text's colour. Default `"#191F28"` |
| `accent` | the colour of `**words**`. Default `"#3182F6"` |
| `marker` | the colour of the bar behind `==words==`. Default `"#FFE066"` |
| `align` | `left`, `center` or `right`. Default `center` |
| `valign` | `top`, `middle` or `bottom`. Default `middle` |
| `pad` | the margin in pixels around the text. Default 80 |
| `leading` | the line height, a multiple of the font size. Default 1.18 |
| `tracking` | the letter spacing in em. Default −0.025 |
| `shadow` | a CSS `text-shadow`, for text over video. Default none |

- `rise`: each character rises into its line from below, the line clipping it.
- `slam`: each word shrinks into place from 2.3 ×, fading in out of a blur.
- `pop`: each character grows from nothing with an overshoot.
- `blur`: characters come into focus from the middle of each line outwards, while the line's tracking closes from 0.18 em.
- `cascade`: each word drops into its line from above with a bounce, the line clipping it.

### morph

Lucide line icons (24 by 24, ISC licence) that change one into the next. Each is a stroke over a round badge, with a caption under it, and each change turns the strokes of one icon into those of the next.

| Key | Meaning |
| --- | --- |
| `icons` | the icons in order, each a Lucide icon name or `{"icon", "label", "color"}`: its name, its caption, and its stroke colour in place of `color`. Default `["bell", "check", "heart"]` |
| `at` | the second the first icon shows. Default 0.1 |
| `hold` | the seconds each icon stays between changes. Default 0.7 |
| `morph` | the seconds a change takes, above 0. Default 0.55 |
| `size` | the icon's size, as a share of the picture's shorter side. Default 0.5 |
| `color` | the stroke colour. Default `"#3182F6"` |
| `stroke` | the stroke width, in the icon's 24 units. Default 2 |
| `badge` | the colour of the circle behind the icon, 1.5 times its size, or `false` for none. Default `"#E8F3FF"` |
| `label` | the caption colour. Default `"#191F28"` |
| `font` | the font list. Default the shared font |
| `draw` | the first icon's stroke is drawn along its length as it shows. Default `true` |

- **Layout.** The badge, or the icon where there is no badge, is centred with the caption under it when any icon has one: a gap of 0.14 times the icon's size, then a line of bold type 0.2 times its size. The group is centred in the picture.
- **Times.** From `at` the icon and badge grow from 0.9 to 1 over 0.4 s. With `draw`, each subpath of the first icon is stroked from its start to its end over 0.6 s (`inOut`) while the badge grows with `backOut` over 0.5 s. Change i starts at `at` + 0.6 (with `draw`) + `hold` + (i − 1) × (`morph` + `hold`) and runs `morph` seconds with `expoInOut`, the stroke colour going to the next icon's. The badge swells by up to 12% over 1.2 × `morph` at each change.
- **A change.** Each icon is one outline: its shapes as paths in absolute commands, each subpath sampled into points with every corner among them. The subpaths of two icons are paired nearest first by centre and size, and a subpath left over shrinks into, or grows out of, the nearest subpath of the other icon. Each pair is read in the way that moves its points least, and its points turn about the moving centre of the pair by a rotation the pair shares, their distance from the centre going from one icon's to the other's. So a stroke turns as it changes and does not shrink to a point. At rest the icon is its own path.
- **Caption.** The caption is the label of the icon shown, which passes to the next one halfway through a change. It fades in over 0.25 s and rises 20 pixels over 0.4 s (`expoOut`).

### drop

Text chips and emoji that fall one by one from above the picture, bounce, roll and pile up on the floor as rigid bodies, stepped from 0 in steps of 1/240 second.

| Key | Meaning |
| --- | --- |
| `items` | the chips in the order they fall, each a string or `{"text", "color", "ink", "size", "shape"}`. `shape` is `pill`, `circle` or `box`. Default `shape`: `circle` for emoji of up to three characters, else `pill`. Default `["송금", "💸", "자동이체", "적금", "🎉", "카드", "100%", "계좌", "환전", "✨", "투자", "대출"]` |
| `at` | the seconds the first chip is let go. Default 0.1 |
| `every` | the seconds between one chip and the next. Default 0.12 |
| `from` | where chips are let go: `top` (wide), `center` (a narrow chute) or `sides` (left and right in turn). Default `top` |
| `floor` | the floor's height, as a share of the picture's height from the top. Default 0.96 |
| `walls` | walls at the left and right edges. Default `true` |
| `size` | the font size in pixels. Default 6% of the width |
| `colors` | the chip colours, taken in turn by chips that are not emoji. Emoji chips are white. Default `["#3182F6", "#FFD23F", "#FF6B9A", "#34C77B", "#8B5CF6", "#5BC0FF"]` |
| `ink` | the text colour on a chip. Default `"#191F28"` on a light chip colour, white on any other |
| `bounce` | the restitution of the chips. Default 0.35 |
| `tilt` | the largest starting tilt in degrees, either way. Default 25 |
| `seed` | the seed of the starting places and tilts. Default 3 |
| `font` | the font list. Default the shared font |
| `shadow` | a soft shadow under each chip. Default `true` |

## What it does not cover

- The scenes `phone`, `model` and `lottie`: they are not in this version.
- A scene's own code from the user: the scenes are the seven above.

## Check

```
source/graphics/build.sh
node --test --test-concurrency=1 'source/graphics/Tests/*.test.js'
```
