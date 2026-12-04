# graphics/render

Fills each `graphics/render` request of a document with an image sequence it draws: kinetic text, a rolling counter, a chart or a donut that draws itself, line icons that change into one another, confetti, falling chips, a transition wipe, a drifting backdrop, a phone or a glTF model turning under studio lights, a desktop or browser window showing a screenshot or a screen recording, a Lottie animation, or a scene module of your own.

A request stands where media does and names a scene, its arguments and, where its clip does not give it, its duration. The tool draws the scene in headless Chrome, frame by frame, into a directory of PNG or JPEG files, and replaces the request with `{"kind": "imageSequence", "directory": <dir>, "fps": <fps>}`. The clip that carries it is one clip, with its own `position`, `scale`, `opacity`, animation and `parent`.

The pack's `media/` holds three sounds to go with the scenes, `graphics/whoosh.wav`, `graphics/pop.wav` and `graphics/tick.wav`, and [Sound effects for motion graphics](../../../../document/howto/sound-effects.md) shows where to place each against a scene.

## Running it

```
frames graphics/render [--cache <dir>] [--chrome <path>] [--pages <n>] [--args <args.json>] <document.json | ->
```

It is one Node script in the tool's directory of the pack `graphics`, `packs/graphics/tools/render/`. It needs Node 22.15 or later and Google Chrome. Its libraries are copied into `tools/render/vendor/` by `source/graphics/build.sh`: run that once, then `frames install "$PWD/packs/graphics"`. It prints the filled document on standard output, so it chains into the next tool or into `render`:

```
frames graphics/render /path/to/edit.json | frames render - -o /path/to/out/edit.mp4
```

| Option | Meaning |
| --- | --- |
| `<document.json \| ->` | the document, an absolute path, or `-` for standard input. It is a sequence document |
| `--cache <dir>` | where drawn sequences are kept and found again, an absolute path. Default `~/Library/Caches/frames-graphics` |
| `--chrome <path>` | the Chrome executable that draws, an absolute path. Default `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome` |
| `--pages <n>` | the browser pages that draw one request at once, each over its own run of frames, a whole number above 0. Default 4. A request gets one page for each 20 frames at most |
| `--args <args.json>` | the arguments of a template document, an absolute path. `frames theme` and `frames timeline` read the document with them, since an argument can change its theme and its clips' ranges. Default: none, so a template takes its defaults |
| `--help` | prints the usage |

The tool asks the frames that runs it, which frames names in the environment variable `FRAMES_EXECUTABLE`, for the theme each request's sequence resolves with, the faces of the pack fonts that theme's `font` is set in, and the media range each clip plays, and passes on to it the options frames writes before a tool's name (`--theme`, `--renderer` and the rest). It asks about a copy of the document in which each request is an image sequence of one transparent frame that lasts the request's frames, or a day where it gives no `duration`, another tool's `media` request a day's such sequence, its `area` or `crop` request the rectangle `[0, 0, 1, 1]`, and its `motion` request is removed: `frames timeline <copy> --json` once, and `frames theme <copy>` and `frames theme <copy> --faces` once for each sequence that holds a request, each with `--nested <place>` for a nested one. A document without a request is printed as it is and frames is not asked. Without `FRAMES_EXECUTABLE`, as when the tool is run other than by frames, a document with a request stops, and a command of frames that fails stops with what it wrote. Another tool's request anywhere else stops, to be filled first.

What the tool cannot fill stops with `graphics/render: <place>: <reason>` on standard error and exit code 1, and nothing is printed. A scene that stops on its arguments while it is set up stops with `<place>: the scene "<name or path>" failed: <reason>`. Each request drawn or found writes one line on standard error with its scene, frame count and directory.

- **A drawn request is not drawn again.** Its frames go into `<cache>/<key>`, the key a hash of the tool's code and library versions, the scene, size, fps, frame count, args, quality, the colours and font of the theme, the faces of the pack fonts that font is set in (Font, under Shared arguments) with the size and modification time of each face's file, the size and modification time of each file named in args, and for a scene module those of each file in its folder. A request whose directory exists takes it as it is. Frames are drawn into a partial directory, `<key>.partial-<pid>` with the id of the drawing process, that is renamed when all are written.
- **Last use.** A sequence directory's modification time is when it was last used: the tool sets it to now when it renames the directory into place and when it finds it for a request. [`graphics/clean`](../clean/README.md) removes from the cache the sequences not used for a number of days, or all of them, and the partial directories of drawings that stopped.
- **The frames.** A request has round(`duration` × `fps`) frames, at least 1, named `00000.png`, `00001.png` and on. Frame f is the scene at f / `fps` seconds. The scene runs over the frames' own length, frames / `fps` seconds, which is `duration` rounded to whole frames. An opaque scene (`backdrop`) is written as JPEG at quality 0.95, `00000.jpg` and on. Every other scene is PNG with alpha, transparent where the scene draws nothing.

## The request

```json
{ "kind": "media", "at": [1, 4],
  "media": { "tool": "graphics/render", "scene": "counter", "duration": 3,
             "args": { "to": 12840, "unit": " users", "label": "Sign-ups" } } }
```

| Key | Meaning |
| --- | --- |
| `tool` | `"graphics/render"`. Required |
| `scene` | `sweep`, `confetti`, `backdrop`, `counter`, `chart`, `kinetic`, `morph`, `drop`, `phone`, `window`, `model` or `lottie`, or the absolute path of a scene module, a `.js` file (Your own scene). Required |
| `duration` | the seconds the scene lasts, above 0. Default: the end of the media range its clip plays, the `source` end `frames timeline` gives the clip whose `media` the request is, so the scene runs from media time 0 to the last media time the clip shows and the frames before the clip's start are drawn and not shown. Where that range runs to the media's own end (a storyline clip without `out`, a single-time `at` without `out`, or `loop` without `out`) the length is not known and the request stops: `<place>.media: duration: the clip plays its media to the media's own end, so the scene's length is not known: write "duration"`. While a request has no `duration`, another tool's `media` request still in the document stops, naming it, to be filled first, since its length may set the clip's range. A given `duration` is not checked against the clip, whose media holds or loops past it as any media |
| `size` | the picture's `[width, height]` in pixels, whole numbers from 1 to 16384. Default: the `format.size` of the sequence the request is in |
| `fps` | the frames a second it is drawn at, above 0. Default: the `format.fps` of the sequence the request is in |
| `args` | the scene's arguments, an object. Each key the scene takes has a default (below). A key it does not take stops, and so does a value of another type than a default that is a number, string or boolean |
| `quality` | `{supersample, blur, shutter, draft}`. Default: the scene's |

| Quality key | Meaning |
| --- | --- |
| `supersample` | the picture is drawn n times wider and higher and averaged down, a whole number from 1 to 4. A picture whose longer side times `supersample` is past the GPU's texture size (16384 on Apple GPUs) stops at its first frame |
| `blur` | the samples drawn for each frame and averaged, a whole number from 1 to 32. 1 is no motion blur |
| `shutter` | the share of the frame the shutter is open, from 0 to 1. Default 0.5 |
| `draft` | `true` draws with `supersample` 1 and `blur` 1, whatever they are given as. Default `false` |

| Scene | `supersample` | `blur` |
| --- | --- | --- |
| `sweep`, `confetti`, `drop`, `phone`, `window`, `model`, `lottie` | 2 | 5 |
| `kinetic`, `morph` | 1 | 3 |
| `counter`, `chart`, `backdrop` | 1 | 1 |

- **A frame is a function of its time and the arguments.** The page runs on a virtual clock that the tool sets, not on real time. Sample i of `blur` N for frame time t is drawn at max(0, t + (`shutter` / `fps`) × ((i + 0.5) / N − 0.5)), so the samples spread over the open shutter centred on the frame. The samples are summed as premultiplied colour in half floats with equal weights and reduced by the supersample scale. So the same request draws the same bytes for any split of its frames into pages.
- **A request stands where media does**: a media clip's or a storyline clip's `media`, at any depth of compound clips written as sequence objects. One anywhere else outside `metadata` is filled the same way, and frames stops on the document if the place takes no media. A request for another tool is left as written.

## Shared arguments

- **Ease.** An `ease` argument is one of `linear`, `in`, `out`, `inOut`, `expoOut`, `expoIn`, `expoInOut`, `quintOut`, `sineInOut`, `backOut`, `spring`. Each takes progress clamped to 0 to 1. `in`, `out` and `inOut` are cubic. The `expo` curves are 2^(10k − 10) moved and scaled to run from exactly 0 to exactly 1. `backOut` and `spring` overshoot once and settle.
- **Colours** are the name of a colour of the theme the request's sequence resolves with, such as `"accent"`, `"text"` or a colour the document's `theme` adds, or CSS colour strings, such as `"#3182F6"` or `"rgba(0, 0, 0, 0.5)"`. A theme colour's name is taken before CSS, so a theme colour named `"blue"` is the theme's. Every colour argument takes them, those inside lists and items (`lines[].color`, `icons[].color`, `items[].color`, `items[].ink` and `chart`'s `data[].color`) among them, and `phone`'s `finish` after its own names. A colour that is neither stops the scene: `<place>: the scene "counter" failed: accent: "acent" is neither a theme colour (accent, background, shadow, text) nor a CSS colour`.
- **Font.** `counter`, `chart`, `kinetic`, `morph` and `drop` take `font`, a CSS font-family list. Default: the `font` of the theme the request's sequence resolves with, each family quoted, `"Helvetica Neue", "Apple SD Gothic Neo"` under the base theme, as a document's titles. Where that `font` is written in a pack, the faces of the pack's `fonts/` that it is set in, as `frames theme --faces` reports them, are loaded into the page before the scene is set up, each under its family with the weight, width and style frames gives it, in reverse of the order frames lists a family's faces in, so that among faces that match equally the page takes the one frames takes. So the default font draws in the faces the document's titles are set in, a family that only the pack's `fonts/` holds among them, and a `font` given in args that names a family of those faces draws in them too. A face of a collection file (`.ttc`) is taken out of it into a font of its own, so each face loads as the one frames uses. Every other family is a font installed on the system. A face that fails to load stops: `<place>: the scene "<name>" failed: cannot load the face <PostScript name> of the theme's font "<family>" from <file>: <reason>`. Where a scene asks for a weight of 600 or more and the face matched is lighter than 600, Chrome draws it thickened, which a document's titles are not.
- **Emphasis.** In `kinetic` lines, `**words**` are drawn in `accent` and `==words==` get a marker bar behind them. The marks themselves are not drawn.
- **Studio.** `phone` and `model` are lit by `studio`: `dark` or `bright`, the same 12 by 8 by 12 room with walls `#0b0c0f` or `#d8dadf` and five glowing panels (a 5 by 2.2 soft box above at 5 times white, strips left and right at 3.6 and 2.6, a fill in front at 1.2 and a kick behind at 1.6), blurred into a reflection environment, or the absolute path of an equirectangular `.hdr` image used as that environment. Its strength is `light`.
- **Files.** `phone` takes files as `media` and `studio`, `window` as `media`, `model` as `file` and `studio`, and `lottie` as `file`. Such an argument given as an absolute path stops unless a file is there. The file is served to the page with the directory it is in, and its size and modification time go into the cache key. For a `model` `.gltf` or a `lottie` `.json`, which name files beside them, the files in that directory, at any depth, go into the key too. A directory of more than 4000 files stops, so keep such a file in a folder of its own.

### sweep

A wipe of coloured layers that covers the whole picture at the middle of its duration: the layers come in back one first and go out the other side back one last, so a sweep placed at [cut − `duration`/2, cut + `duration`/2] hides the cut. The cover holds over the frame at the middle, or the two either side of it when the frame count is odd, whatever the shutter. A sweep of one frame stops.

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
| `at` | the seconds the burst or the cannons fire, each piece of a burst within 0.04 s after it and of the cannons within 0.06 s, or the rain starts. Default 0.1 |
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
| `bump` | the number grows to 1.06 × as it lands, at its largest 1/12 s after `at` + 0.85 × `dur`, and settles back. Default `true` |
| `enter` | the number rises and fades in over the first 0.4 seconds. Default `true` |
| `font` | the font list. Default the shared font |

### chart

A bar, line or donut chart that draws itself, its values counting up with it: bars grow one after another, bar i of n from `at` + i × (`dur` / n) × 0.55 over (`dur` / n) × 2.2 seconds on `expoOut`, so each starts when the one before is about four fifths grown; the line draws from left to right with the area under it, and each dot pops in as the line reaches it; the donut's ring sweeps in clockwise from 12 o'clock.

| Key | Meaning |
| --- | --- |
| `type` | `bar`, `line` or `donut`. Default `bar` |
| `data` | the values: numbers, labelled 1, 2, 3 and on, or `{"label", "value"}` objects, which may carry a `color` for their bar, dot or segment. A `donut`'s values are 0 or more. Default `[42, 58, 51, 73, 66, 94]` |
| `at` | the seconds the drawing starts. Default 0.2 |
| `dur` | the seconds the drawing takes, above 0. Default 1.4 |
| `color` | the bars, the line and its dots, and the donut's segments, where a data entry gives no `color` of its own. Default `"#3182F6"` |
| `muted` | the bars, dot outlines and segments other than `highlight`, where `highlight` is given, and the colour a donut's segments move toward. Default `"#D1D6DB"` |
| `highlight` | the index from 0 of the bar, dot or segment to stress: its value is larger and in its bar's, dot's or segment's colour, and a donut's centre shows its value. Default none |
| `unit` | text after each value. Default none |
| `decimals` | the digits after the decimal point of each value, a whole number from 0. Default 0 |
| `values` | the values above the bars or dots, or a donut's number in its centre and values in its legend. Default `true` |
| `labels` | the labels under the axis, or a donut's legend. Default `true` |
| `text` | the labels' and values' colour. Default `"#4E5968"` |
| `radius` | the radius in pixels of the bars' two top corners. Not for `line` or `donut`. Default 14 |
| `pad` | the margin in pixels around the chart. Default 80 |
| `max` | the top of the value axis, above 0. Default 1.15 × the largest value, or 1 where no value is above 0. For a `donut`, the ring's full turn, at least the sum of the values. Default the sum, or 1 where it is 0 |
| `thickness` | the donut ring's width as a share of its outer radius, above 0 and up to 1. Default 0.28 |
| `font` | the font list. Default the shared font |

- **The donut's turn is `max`**, by default the sum of the values. Each value is an arc of value / `max` of the turn, clockwise from 12 o'clock, in order. Where `max` is above the sum, the rest of the turn is the track, drawn in `#E5E8EB` from the start. So a progress ring is one value and a `max`, and parts of a whole are several values: `{"type": "donut", "data": [72], "max": 100, "unit": "%", "labels": false}` is a ring 72% full.
- **Drawing.** The ring sweeps from 12 o'clock clockwise over `at` to `at` + `dur` on the line's `inOut` curve, each segment shown as the sweep passes it and its legend row fading in over 0.04 of the turn from the segment's start, every row whole by the end of the sweep. Each piece, a segment or the track, gives up 0.006 of the turn at each end, or a quarter of its length where that is less, so the pieces stand apart and a small value still shows; a lone segment has round ends, and in a ring of one value nothing gives up a gap. The centre shows the sum swept so far, or with `highlight` the highlight's part of it, counting up with `decimals` and `unit`, in `text` (in the highlight's colour with `highlight`), at max(the font size, 0.42 x the ring's inner radius).
- **Colours.** A data entry's `color` colours its bar, dot or segment in place of `color`. Where `highlight` is given, every other one is in `muted`. Otherwise a donut's segment i of n without a `color` of its own is `color` mixed toward `muted` by i / n in sRGB, so one colour argument gives a monochrome donut.
- **Layout.** With `labels`, the legend, a row for each value of a swatch, the label and with `values` the value, stands right of the ring in a landscape picture (width at least height) and under it in a portrait one, two font sizes away, the ring as large as fits and the two centred together inside `pad`. Without `labels` the ring fills the shorter side less `pad`, centred.
- A value below 0 stops a `donut`, `data[1].value: expected a number of 0 or more, found -3`, and so does a `max` below the sum, `max: expected at least the sum of the values, 70, found 50`. A `max` within a relative 1e-9 of the sum is the sum, so values written to add up to `max` fill the ring.

### kinetic

Lines of text split into characters or words that come in one after another, with emphasis and marker bars, and go out at the end.

| Key | Meaning |
| --- | --- |
| `lines` | the lines, each a string or `{"text", "size", "color", "weight"}`, which wrap at word boundaries. Default `["**Motion** graphics", "drawn frame by frame"]` |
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
| `items` | the chips in the order they fall, each a string or `{"text", "color", "ink", "size", "shape"}`. `shape` is `pill`, `circle` or `box`. Default `shape`: `circle` for emoji of up to three characters, else `pill`. Default `["Idea", "💸", "Draft", "Edit", "🎉", "Cut", "100%", "Mix", "Color", "✨", "Sound", "Share"]` |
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

### phone

A phone model built in code that shows a screenshot or a screen recording and turns under studio lights.

| Key | Meaning |
| --- | --- |
| `media` | the absolute path of a `.png` or `.jpg` screenshot or a `.mp4`, `.mov` or `.webm` recording. A recording that cannot be moved to a frame's time in 10 s stops. Default none: a placeholder screen |
| `in` | the second of the recording the clip starts on. Default 0 |
| `speed` | a multiplier of the recording's playback. Default 1 |
| `crop` | the part of the media shown, `[x, y, width, height]` in media pixels. Default the whole of it |
| `move` | `hero`, `turn`, `orbit`, `float`, `tilt` or `still` (below). Default `hero` |
| `keys` | a path of keys (`at`, `ease` and any of `rx`, `ry`, `rz` in degrees, `x`, `y` in phone heights, `s` the scale), which replaces `move`. Default none |
| `finish` | `natural`, `black`, `white`, `desert`, `blue` or a colour (Shared arguments) for both frame and back. Default `natural` |
| `fit` | the share of the picture's height the phone fills at rest, above 0. Default 0.8 |
| `island` | a black camera pill over the top of the screen. Default `false` with media, `true` without |
| `light` | a multiplier of the studio light and the key light, from 0. Default 1 |
| `studio` | the studio (Shared arguments). Default `dark` |

- **The model** is 71.5 x 149.6 x 8.25 mm: a metal frame, a back plate in the finish's back colour, a black glass front, a 1206 x 2622 screen that takes no light, a glass over the screen that adds only the studio's reflection, five side buttons and a camera island with three lenses. The frame and back colours of the finishes are natural `#b9b4aa`/`#cbc7bf`, black `#3a3a3d`/`#2b2b2e`, white `#dddbd6`/`#efeeeb`, desert `#c6ab8f`/`#d8c4ae`, blue `#4b5a6e`/`#5b6b81`.
- **The screen** is the `crop` of the media scaled to cover 1206 x 2622 and centred, the overflowing side cut, over black. `island` draws a 380 x 112 pill of radius 56, 34 pixels from the top.
- **The recording** moves with the frame's time alone: frame f shows it at `in` + f / `fps` x `speed`, held 1 ms before its end. Motion blur blurs the phone's movement, never the recording.
- **The camera** has a 24 degree field of view and looks straight at the phone from max(1.496 / (`fit` x 2 tan 12°), 0.715 / (min(0.9, `fit` + 0.05) x 2 tan 12° x width / height)), in units of 0.1 m. A tall picture fits the phone's height, a wide one its width.
- **The light** is the studio at `light` and a white key light of 1.6 x `light` from (−2.5, 3, 4), with neutral tone mapping.
- **Moves.** Rotation is y, then x, then z. D is the duration and k1 = min(1.6, 0.55 D).
  - `hero`: from ry −44, rx 18, rz −7, y −1.15, s 0.9 to ry −14, rx 5, rz −1.5, y 0, s 1 at k1 (`expoOut`), then to ry 7, rx 2, rz 0, y 0.012, s 1.03 at D (`sineInOut`). It rises fast and drifts slowly.
  - `turn`: from ry 196, rx 10, rz 2, s 0.94 to ry −10, rx 4, rz 0, s 1 at min(2.2, 0.7 D) (`expoInOut`), then to ry 4, rx 2, s 1.02 at D (`sineInOut`).
  - `orbit`: ry −30 to 330 over D, linear, with rx 8.
  - `tilt`: from ry −26, rx 7, rz −2, s 1 to ry −16, rx 4, rz −1, s 1.03 at D (`sineInOut`).
  - `float`: ry 9 sin(2πt/6), rx 4 + 2 sin(2πt/4.5), y 0.012 sin(2πt/3.2).
  - `still`: facing the camera.

### window

A desktop or browser window that shows a screenshot or a screen recording, posed in 3D over a soft shadow on a transparent picture. Nothing is lit: every material shows its colours as they are, so the screen's pixels come out unchanged.

| Key | Meaning |
| --- | --- |
| `media` | the absolute path of a `.png` or `.jpg` screenshot or a `.mp4`, `.mov` or `.webm` recording. A recording that cannot be moved to a frame's time in 10 s stops. Default none: a placeholder screen |
| `in` | the second of the recording the clip starts on. Default 0 |
| `speed` | a multiplier of the recording's playback. Default 1 |
| `crop` | the part of the media shown, `[x, y, width, height]` in media pixels. Default the whole of it |
| `chrome` | `browser`, a title bar with traffic lights and a rounded address field showing `url`; `app`, a title bar with traffic lights and `title` centred; or `none`, the screen alone. Default `browser` |
| `url` | the text of the address field. Default `"example.com"` |
| `title` | the text of an `app` bar. Default `""` |
| `appearance` | the bar's colours, `light` or `dark`. Default `light` |
| `move` | `rise`, `tilt`, `push`, `float` or `still` (below). Default `rise` |
| `keys` | a path of keys (`at`, `ease` and any of `rx`, `ry`, `rz` in degrees, `x`, `y` in window heights, `s` the scale), which replaces `move`. Default none |
| `fit` | the share of the picture's width the window fills at rest, above 0. Default 0.8 |
| `shadow` | the opacity of the shadow under the window, from 0 to 1. 0 draws none. Default 0.35 |

- **The screen** takes the aspect of the `crop`, or of the media, and its picture is that many pixels, scaled down to at most 3840 on the longer side. The media is drawn into it whole. The placeholder is a 1920 x 1080 dashboard of an app.
- **The window** is one rounded rectangle, the bar over the screen in one picture, with a hairline border. Its sizes are given for a screen 1920 pixels wide and scale with the screen's width: a `browser` bar 88 pixels high and an `app` bar 56, corners of radius 20, a border of 2, traffic lights of radius 12 whose centres are 36, 76 and 116 from the left, `#ff5f57`, `#febc2e` and `#28c840`, an address field 0.42 of the width by 52 with corners of 14, and text of 26 pixels in the shared font list of `graphics/text.js`, 500 for the address and 600 for the title. Bar, field, text, the line under the bar and border are `#f2f2f4`, `#e3e3e6`, `#3c3c43`, `#d4d4d8` and black at 22% when `light`, and `#2c2c2e`, `#3a3a3c`, `#e5e5ea`, `#1c1c1e` and white at 16% when `dark`.
- **The shadow** is a black rounded rectangle the window's size, blurred with a standard deviation of 36 and moved 28 down (pixels of a 1920 screen), on a plane just behind the window that turns and moves with it, at `shadow`.
- **The recording** moves with the frame's time alone: frame f shows it at `in` + f / `fps` x `speed`, held 1 ms before its end. Motion blur blurs the window's movement, never the recording.
- **The camera** has a 24 degree field of view and looks straight at the window, whose width is 1 and height H, from max(1 / (`fit` x 2 tan 12° x width / height), H / (min(0.9, `fit` + 0.05) x 2 tan 12°)). A wide picture fits the window's width, a tall one its height.
- **Moves.** Rotation is y, then x, then z. D is the duration and k1 = min(1.4, 0.5 D).
  - `rise`: from rx 18, ry −6, y −0.55, s 0.92 to rx 4, ry −2, y 0, s 1 at k1 (`expoOut`), then to rx 2, ry 2, y 0.01, s 1.02 at D (`sineInOut`). It comes up and settles, then drifts slowly.
  - `tilt`: from ry −18, rx 8, rz −1, s 0.96 to ry −12, rx 5, rz 0, s 0.98 at D (`sineInOut`).
  - `push`: s from 1 to 1.08 over D (`sineInOut`).
  - `float`: ry 4 sin(2πt/6), rx 3 + 1.5 sin(2πt/4.5), y 0.01 sin(2πt/3.2).
  - `still`: facing the camera.

### model

A glTF model (`.glb` or `.gltf`) centred and fitted to the frame in a lit studio, turning or posed along a path, with a soft contact shadow under it.

| Key | Meaning |
| --- | --- |
| `file` | the model, the absolute path of a `.glb` or `.gltf` file. The files a `.gltf` names beside it are served with it. Required |
| `move` | `turntable`, `hero`, `float`, `pop` or `still`. Default `turntable` |
| `keys` | a path of keys `{"at", "rx", "ry", "rz", "x", "y", "s", "ease"}` in place of `move`: degrees, `x` and `y` in model heights, `s` a scale. Default none |
| `turn` | degrees the model is turned about its vertical axis before any move, to choose its front. Default 0 |
| `tilt` | degrees the camera looks down from above the model, between −90 and 90. Default 12 |
| `fit` | the share of the frame the model's bounding sphere reaches, above 0. Default 0.72 |
| `studio` | the studio (Shared arguments). Default `bright` |
| `light` | the strength of the light, 0 or more. Default 1 |
| `shadow` | a soft shadow on the floor under the model. Default `true` |
| `play` | the name or index of an animation in the file, set to the frame's time. Default none |

- **Fitting.** The centre of the model's bounding box goes to the origin and the model is scaled by 1 / max(height, 0.8 x width, 0.8 x depth), measured in the file's rest pose. Hm is its height after that and R half the diagonal of its box.
- **Camera.** A 26 degree vertical field of view looks at the origin from `tilt` degrees above, at a distance of max(R / (`fit` tan 13°), R / (`fit` tan 13° x width / height)).
- **Light.** The studio at `light`, with a directional light of 1.2 x `light` from (−2, 4, 3).
- **Shadow.** An ellipse 2.2 R wide and 1.4 R deep on the floor at −Hm / 2: black at 42% in the middle, 16% halfway out, nothing at the edge. It moves and scales with the model and does not turn with it.
- **Moves.** Rotation is applied y, then x, then z, and `x`, `y` are in units of Hm. `turntable`: ry from −20 at 0 s to −20 + min(360, 50 x `duration`) at the end, linear, so 50 degrees a second and never past a full turn. `hero`: ry −70, y −0.9, s 0.85 at 0 s; ry −12, y 0, s 1 at min(1.6, 0.55 x `duration`) (`expoOut`); ry 10, s 1.03 at the end (`sineInOut`). `pop`: s 0.001, ry −40 at 0 s; s 1, ry 0 at min(0.7, 0.4 x `duration`) (`spring`); ry 12 at the end (`sineInOut`). `float`: ry 14 sin(2πt / 5), rx 3 sin(2πt / 4), y 0.02 sin(2πt / 3). `still`: front on.
- **Glass.** A material that transmits light is drawn as clear glass instead: no transmission, opacity at most 0.18, roughness at most 0.05, no depth write, because the transparent background behind it would draw black.
- **Animation.** With `play`, the clip is set to the frame's time, repeating, and each frame stays a function of its time. A name or index the file does not have stops, naming the animations it has.

### lottie

A Lottie animation (JSON) drawn with lottie-web's canvas renderer at its own frame for the time, in between whole frames too.

| Key | Meaning |
| --- | --- |
| `file` | the absolute path of a Lottie JSON file. Images it names are read from beside it. A `.lottie` archive is not read: give the JSON inside it. Required |
| `fit` | `contain` (the whole animation, with transparent bars where the aspect differs) or `cover` (fills the picture, cropped). Default `contain` |
| `speed` | the playback rate. Default 1 |
| `from` | the Lottie frame drawn at 0 seconds. Default the animation's first frame, `ip` |
| `loop` | `true` plays round and round, `false` holds the last frame. Default `false` |
| `tint` | a colour every visible pixel is turned to, alpha kept, for one-colour icons. Default none |

- The Lottie frame at time t is `from` + t x `fr` x `speed`, with `fr` the frame rate in the JSON. It is not rounded: lottie-web draws in between whole frames.
- With `loop` the frame wraps round [`ip`, `op`), a loop of `op` − `ip` frames, as lottie-web plays one. Without it the frame is held at `ip` before the start and at `op` − 1 after the end.
- `tint` paints the colour over the picture with the picture's own alpha (`source-in`), so a translucent tint also lowers the alpha.

## Your own scene

A `scene` given as an absolute path is a scene module, a `.js` file. A path where no file is, or a file that does not end in `.js`, stops. The tool imports the module in Node to read its exports, then the page imports it and draws it like a scene of the tool, with the same frames, quality, motion blur and cache.

```js
import { color } from "graphics/color.js";
import { ease } from "graphics/ease.js";

export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
export const defaults = { fill: "accent", at: 0.2 };

export default async function bar({ canvas, args }) {
  const { fill, at } = { ...defaults, ...args };
  const paint = color(fill, "fill");
  const context = canvas.getContext("2d");
  return (time) => {
    context.clearRect(0, 0, canvas.width, canvas.height);
    context.fillStyle = paint;
    context.fillRect(0, 0, canvas.width * ease("expoOut", (time - at) / 0.8), canvas.height);
  };
}
```

| Export | Meaning |
| --- | --- |
| `kind` | `"canvas"`: the scene draws each sample into `canvas`. `"dom"`: the scene lays out elements in `root`, and each sample is a screenshot of the page. Required |
| `quality` | the scene's `{supersample, blur}`, whole numbers from 1 to 4 and from 1 to 32. Required |
| `defaults` | the arguments the scene takes, each with its default, `{}` for none. A request's `args` is checked against it: a key it does not have stops, a default that is a number, string or boolean fixes the type of the value, and any other default, `null` among them, takes any value. Required |
| `files` | the arguments that take a file, each with the extensions of a file that reads the files beside it, as the scenes of the tool use it: `{"file": [".gltf"], "studio": []}`. Such an argument given as an absolute path is served to the page as a URL (Files, under Shared arguments). Optional |
| `opaque` | `true` writes the frames as JPEG at quality 0.95. Optional |
| default | an async function of `S` that sets the scene up and gives the function that draws it, `(time, frame) => void` or a promise. Required |

An export of another type stops with `<place>.scene: <path>: <export>: <reason>`, and so does a module that cannot be imported in Node.

| `S` | Meaning |
| --- | --- |
| `w`, `h` | the picture's width and height in pixels |
| `fps`, `frames`, `duration` | the frame rate, the frame count, and the seconds the frames last, `frames` / `fps` |
| `ss` | the supersample |
| `args` | the request's `args` as given, not merged with `defaults`, each file argument replaced by its URL, and with `font`, the theme's font as a CSS font-family list (Font, under Shared arguments), where `defaults` has `font` and `args` does not |
| `canvas` | for `canvas`, the canvas the scene draws into, `w` × `ss` by `h` × `ss` pixels. `null` for `dom` |
| `root` | the element the scene is in, `w` by `h` CSS pixels, positioned and clipping. For `dom` the page is drawn at `ss` device pixels a CSS pixel |
| `lib(name)` | a promise of the library `d3`, `matter` (Matter.js) or `lottie` (lottie-web, canvas renderer) |
| `image(url)` | a promise of the image at `url`, decoded |
| `video(url)` | a promise of a muted video element of `url`, its first frame loaded |
| `seek(element, time)` | moves a video element to `time` seconds, held 1 ms before its end, and resolves when the frame there is shown. A seek not done in 10 s fails |
| `icon(name)` | a promise of the SVG text of the Lucide icon `name` |
| `script(url)` | loads the classic script at `url` |

- **The draw function** is called once for each sample of each frame: `time` is the sample's seconds and `frame` the frame's index. With `blur` above 1 a frame's samples fall before and after its time. Each page draws its own run of frames, so the function draws the whole picture for `time`, clearing what the call before it drew, and what it draws follows from `time`, `frame` and the arguments alone.
- **The clock.** Before each call the page's clock is set to the sample's time. `performance.now()` gives it in milliseconds, and `Date.now()` and `new Date()` give 1 January 2026 00:00 UTC plus it. Each `requestAnimationFrame` callback waiting runs once with it, and every animation of the document (CSS animations and transitions, Web Animations) is paused with its current time set to it. `setTimeout` and `setInterval` run on real time, and `Math.random` is not seeded: `graphics/random.js` gives numbers that are the same each time.
- **The top level runs in Node.** The module's top level does not touch `document`, `window` or any other global of the browser, and imports only the shared helpers and files beside it. `three` and `three/addons/...` resolve only in the page, so a module that imports them, `graphics/studio.js` among them, is imported inside the default function: `await import("graphics/studio.js")`.
- **Files beside it.** The module's folder is served with it, so a relative import reads a module beside it and `new URL("./logo.png", import.meta.url)` is the URL of an image beside it. Every file in the folder, at any depth, goes into the cache key, so keep a scene module in a folder of its own with the files it reads: a file that changes beside it draws the scene again, and a folder of more than 4000 files stops.

The shared helpers are imported as `graphics/<file>`, in Node and in the page:

- `graphics/ease.js`: `ease(curve, k)`, `k` clamped to 0 to 1 on a curve of `curves` (the `ease` names of Shared arguments) or a function, `clamp`, `quartOut`, `bounceOut` and `backOutWith(overshoot)`.
- `graphics/random.js`: `seeded(seed)`, a generator of numbers in [0, 1) that repeats for a seed, and `between(random, low, high)`.
- `graphics/color.js`: `color(value, name)`, `value` as a CSS colour: the name of a colour of the theme the request's sequence resolves with gives its value, and any other string is taken as CSS. One that is neither throws `<name>: <value> is neither a theme colour (<names>) nor a CSS colour`, so called while the scene is set up it stops the scene naming the argument. It reads the theme in the page alone. `channels(context, color)`, a CSS colour as [red, green, blue, alpha] read through a 2D context, or for a colour outside sRGB, such as `color(display-p3 ...)`, read from one sRGB pixel it is drawn into.
- `graphics/text.js`: `FONT`, the font list `Pretendard, "Apple SD Gothic Neo", "Helvetica Neue", sans-serif`, and `emphasis(text)`, the runs of `text` with `**accent**` and `==marked==` words.
- `graphics/keys.js`: `keyed(keys, time)`, the values a path of keys gives at `time`.
- `graphics/outline.js`: the outlines of line icons and the morph of `morph`: `commands`, `absolute`, `pathString`, `shapePath(element)`, `pairs(source, target)` and `between(pair, k)`.
- `graphics/sampling.js`: `sampleTimes(frame, fps, blur, shutter)`, the times of a frame's samples, and `frameCount(duration, fps)`.
- `graphics/studio.js`: the three.js `THREE`, `renderer(canvas)`, `environment(renderer, studio)`, `pose(turner, mover, values, unit)` and `checkedKeys(keys, names, curves)`, the renderer and poses of `phone`, `window` and `model` and the studio of `phone` and `model`.
- `graphics/screen.js`: what `phone` and `window` share to show a screenshot or a recording: `number(name, value, low)`, `checkedCrop(crop)`, `mediaKind(media)` and `loaded(media, kind, {image, video})` for the `media`, `in`, `speed` and `crop` arguments; `trace(path, width, height, radius)`, `roundedRectangle(THREE, ...)` and `plate(THREE, ...)`, a rounded rectangle traced into a 2D context or a three.js shape and a flat plate of it; `roundedPath(context, ...)`; `fitDistance(field, aspect, width, height, widthShare, heightShare)`, the camera distance that fits a rectangle; and `playback(source, paint, {start, speed, fps, seek})`, the function of a frame's index that moves a recording to its time and paints it.

## Check

```
source/graphics/build.sh
(cd source/frames && swift build -c release)
node --test --test-concurrency=1 'source/graphics/Tests/*.test.js'
```

The tests run the tool as frames runs it, with `FRAMES_EXECUTABLE` set to `source/frames/.build/release/frames` and `FRAMES_HOME` to an empty temporary folder.

The tests of `phone` and `window` make their recordings with `swift` (Xcode or its command line tools), and those of `lottie` read the test animations `build.sh` installs in `source/graphics/node_modules/lottie-web`.
