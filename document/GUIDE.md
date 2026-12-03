# Guide

How an edit is made with frames, how to write a guide, a how-to and a tool, and how to change a document without changing what it shows. frames' engine turns a document written out in values, with its media, into a result, and finds no value itself: a pack gives values names and carries tools, programs that read media and frames' reports and write values into the document before resolve ([FRAMES-25](../spec/FRAMES-25/SPEC.md#layers)). The rules are in the [specification](../spec/README.md), packs and templates in [PACK.md](PACK.md), presets in [PRESET.md](PRESET.md), and the commands and keys in the [README](../README.md).

## How an edit is made

An edit is made the way it is made in any NLE: look at the material, cut it, check it, and go round until it holds ([FRAMES-25](../spec/FRAMES-25/SPEC.md)). frames keeps no state between commands, so the document is the project and every command reads it again.

Run `frames` without arguments for the list of commands. Every path given to frames is absolute.

### 1. Look at the material

Know what you have before you write a time or a place.

```sh
frames probe /path/to/recording.mov
frames sheet /path/to/recording.mov -o /path/to/out/overview.png --step 1
frames sheet /path/to/recording.mov -o /path/to/out/close.png --from 1 --to 2.5 --step 0.5
```

```
kind video
size 1280x720
duration 4
fps 30
alpha no
color space rec709, 8 bit
audio 2 channels, 48000 Hz
pages none
```

- `probe` gives the size, length, frame rate, alpha and sound. The size is in media pixels, a video's clean aperture made square by its pixel aspect ratio, which every place and crop is written in. Write the document's `format` from it, or decide how the material is conformed when it differs. `probe --frames --json` also gives the media time of every frame, the times a frame is named by in motion data.
- `extract` writes frames as PNGs at full size, of a video, an image sequence, an image, a page of a PDF (with `--page` where it has more than one) or a document. `--step frame` writes every frame of the range once, `--color-space` reads the medium as a clip that writes that `colorSpace` shows it, and `--json` names each file with the media time of its frame and the scale of its pixels, 1 for every medium but a page, which is drawn at 4 pixels per point or the largest scale the decoder holds it at. `extract <source> -` writes the same frames to standard output as a stream of PAM images, each header carrying its frame's time and the scale on the comment lines `# time <t>` and `# scale <s>`, its pixels the PNG's bytes with straight alpha. A program reads it from a pipe as it comes and closes the pipe when it has the frames it needs, and `extract` then ends with 0. A person keeps a stream by sending it to a file, `> frames.pam`.
- Lay the whole video out with `sheet` every 1 to 2 seconds to find the parts that matter, then again every 0.5 seconds over the part you chose. Each frame is labelled with its media time. On a storyline clip without `timeRemap`, clip time is media time ([FRAMES-8](../spec/FRAMES-8/SPEC.md)), so a time read from a sheet goes straight into `in`, `out`, a connected clip's `at` and the clip's keyframes.
- Listen to the sound in a player: where speech starts and ends, where the beat falls, where a noise has to be cut around. A picture cut against the sound is decided here.
- Where a place has to be found or tracked, track it with the tool `tracking/track`. Where it is found by its text on screen, read the frame with the tool `ocr/recognize` and write the rectangle it reports. A plane seen in perspective, a screen or a sign a `cornerPin` is laid on, is tracked with `tracking/track --tracker planar`. The two tools are in the packs `tracking` and `ocr`, built and installed as the [README](../README.md#build) shows.

```sh
frames ocr/recognize /path/to/recording.mov --at 1
frames tracking/track /path/to/recording.mov --at 1 --area '[158, 385, 180, 26]' --to 2
```

```
size 1280x720
[160, 185, 227, 26]  Subtotal $42.00
[160, 285, 217, 29]  Shipping $5.00
[158, 385, 180, 26]  Total $47.00
```

`ocr/recognize` prints each recognised line with its rectangle in media pixels, which are the coordinates of a storyline or media clip's own `crop` and `mask`, of the positions and quads of its `motion` and of a clip parented to it ([FRAMES-2](../spec/FRAMES-2/SPEC.md)): `[158, 385, 180, 26]` is the line `Total $47.00`, and `[150, 377, 196, 42]` the same line with 8 pixels of room on every side. A document can also hold a request for the line by its text, `{"tool": "ocr/find-text", "text": "Total", "padding": 8}`, and have the tool `ocr/find-text` fill it with the rectangle `ocr/recognize` finds, so it keeps working on a new take ([ocr/find-text](../packs/ocr/tools/find-text/README.md)). `ocr/recognize --from --to --step` reads a range and shows when a line appears, moves or leaves ([ocr/recognize](../packs/ocr/tools/recognize/README.md)). `tracking/track` prints motion data, a sample on every frame it tracked with the target's position, scale and rotation there, which a clip's `motion` takes as it is printed ([FRAMES-12](../spec/FRAMES-12/SPEC.md), [tracking/track](../packs/tracking/tools/track/README.md)). Motion data is a value like any other, so a move read off a sheet can also be written by hand as one span with a sample at each end, `"motion": { "time": 1, "spans": [ [ { "time": 1, "position": [248, 398] }, { "time": 2, "position": [248, 198] } ] ] }`, which moves the clip 200 pixels up over that second of media at a constant speed, its values written on the frame at 1, where the line's centre is at 248, 398. Inside a span the motion is a straight line between samples, so a move that does not run straight is left to a tool, which writes a sample on every frame. A document can also hold a motion request, `{"tool": "tracking/follow", "target": "area"}` that names the clip's own area, corner pin, crop or mask, an area, or another clip whose box is tracked, `{"clip": "<id>"}`, and have the tool `tracking/follow` fill it with motion data from the samples `tracking/track` prints, so `frames ocr/find-text /path/to/edit.json | frames tracking/follow - | frames render - -o /path/to/out/edit.mp4` tracks a line named by its text ([tracking/follow](../packs/tracking/tools/follow/README.md)). A request with `"parts": ["position"]` makes a label follow its target's place alone, upright and at its size, while the target turns and grows. A request with `"tracker": "planar"` tracks a screen in perspective while the run's other requests keep the tracker the tool's own `--tracker` picks.

### 2. Edit the document

Write the storyline, connected clips, titles, shapes, masks and sound. The keys of every object are in [FRAMES-7](../spec/FRAMES-7/SPEC.md).

Every clip says what it is with `kind`: `media`, `audio`, `title`, `rect`, `ellipse`, `path`, `adjustment`, `solid` or `null`. Its content stands beside it under a key of its own, a media clip's or an audio clip's file or template instance as `media`, a title's text as `text`, an adjustment clip's filter as `adjust` and a solid's colour as `color`, so a lower third is `{"kind": "title", "text": "Mina Park", "style": "name"}` and a bar under it `{"kind": "rect", "width": 400, "height": 6, "fill": "accent"}`.

- Cut the storyline with `in` and `out` from the sheets, and put transitions where the picture changes place or time.
- Connect titles, shapes and B-roll to the storyline clip they belong to, so they move when it moves. Put what belongs to the whole sequence (music, a logo) in `clips`. A clip of sound alone, a music bed or a video's sound under other pictures, is `{"kind": "audio", "media": ...}`.
- Give a shape or a title that sits on something in the picture `parent` set to that clip's `id`, and write its area in the clip's media pixels or by the text on screen. It then moves, scales and turns with the picture ([FRAMES-10](../spec/FRAMES-10/SPEC.md)).
- Carry clips that move together with a null, `{"kind": "null", "width": 400, "height": 200, "position": [960, 540]}` or a null with an `area`, and give each of them `parent` set to its `id`. A null draws nothing: its `position`, `scale`, `rotation`, keyframes, animation and `motion` move its children, and a clip area or a point can name its box. It takes no style, `opacity`, `lane`, `mask` or `trackMatte`, and a track matte cannot name it ([FRAMES-11](../spec/FRAMES-11/SPEC.md#null-clips)).
- Ring something on screen with a rect whose stroke has `"align": "outside"`: the stroke lies around the area and covers none of what it marks, its round joins rounding the corners by its width. `inside` keeps a stroke within the outline, and `center`, the default, straddles it. A media clip's `border` takes the same `align` as `{width, color, align}`, inside its box by default ([FRAMES-11](../spec/FRAMES-11/SPEC.md#shapes)).
- Round each corner of a box by its own radius with `"radius": [topLeft, topRight, bottomRight, bottomLeft]`, as CSS `border-radius` writes them: `[16, 16, 0, 0]` is a tab sitting on what is below it, and `[24, 24, 24, 0]` a speech bubble pointing down left. It works on a rect, a media or storyline clip, a rect mask and a text background or highlight, and corners too large for their side all shrink together ([FRAMES-11](../spec/FRAMES-11/SPEC.md#shapes)).
- Bend a `path` shape or a path mask by giving a vertex tangents: a vertex is a point, or `{"vertex": p, "inTangent": [dx, dy], "outTangent": [dx, dy]}`, each tangent an offset from the vertex to a control point, as After Effects writes a path. A segment whose two tangents are 0 is straight. Two tangents pointing in opposite directions make the vertex smooth, and any other pair a corner that takes the stroke's `join`. Trim, dashes and arrowheads follow the curve, and keyframes that write only tangents bend a straight path into a curve ([FRAMES-11](../spec/FRAMES-11/SPEC.md#shapes)). A curved arrow from (200, 600) to (1000, 300), leaving and arriving level:

  ```json
  { "kind": "path", "at": [0, 3], "points": [ { "vertex": [200, 600], "outTangent": [400, 0] }, { "vertex": [1000, 300], "inTangent": [-400, 0] } ],
    "fill": false, "stroke": { "width": 8, "end": "frames/arrow" } }
  ```

- End a stroke with the head its purpose reads as: `frames/arrow` or `frames/line-arrow` to point, `frames/circle` to pin a callout's leader on what it names, `frames/bar` to mark where a span stops, `frames/square` and `frames/diamond` as markers. A pack that needs another head ships it as a file in `presets/head/` ([PRESET.md](PRESET.md#a-head)). Each tip lies on the end of the stroke, so end a pointer on the edge of what it points at, not inside it. Size a head with `{"preset": "frames/line-arrow", "scale": 1.5}` rather than a wider stroke, and keyframe `scale` from 0 to grow the head in after the line is drawn on with `trim` ([FRAMES-11](../spec/FRAMES-11/SPEC.md#shapes)).

- Write right-to-left text in the order it is read, as it is typed. A title takes its direction from its first strong letter, so Hebrew or Arabic needs no key, and a title that reads right to left but starts with a Latin word or a number takes `"direction": "rtl"` in its style. `evaluate` reports each title's `direction` and each character's `level`, odd where it reads right to left ([FRAMES-5](../spec/FRAMES-5/SPEC.md#direction)).
- Set Japanese, Chinese or Korean in columns with `"writingMode": "vertical-rl"` in the title's style. Ideographs and kana stand and Latin words and digits lie on their sides. Give a run a style with `"textOrientation": "upright"` to stand an acronym letter under letter, and `"textCombineUpright": "all"` to set the digits of a date side by side in one square of the column (tate-chu-yoko), as `[{"text": "令和"}, {"text": "6", "style": "date"}, {"text": "年"}, {"text": "12", "style": "date"}, {"text": "月"}]` with a `date` style that sets it. A composition wider than 1 em is narrowed to fit its square; a face's half-width forms, `"features": {"hwid": 1}` in the same style, fit two digits without narrowing. `evaluate` gives a composition's characters one shared `rect`, the square ([FRAMES-5](../spec/FRAMES-5/SPEC.md#horizontal-in-vertical-composition)).
- Give clips an `id` wherever a parent, a track matte, a program or a later edit will name them.
- Bring in templates from packs as media where they fit (a lower third, an end card), and graphics and effects made elsewhere as media too ([motion graphics](howto/motion-graphics.md), [effects](howto/effects.md)).
- When the edit is a kind of result that a form teaches, start from its guide and examples. `frames packs` lists the installed packs. A form is a starting point, and an edit may take it, change it or leave it.

### 3. Check

Checking a document draws only what you ask for and encodes nothing.

```sh
frames timeline /path/to/work/edit.json
frames still /path/to/work/edit.json --at 1.75,2.3,3 -o /path/to/out/check.png
frames sheet /path/to/work/edit.json -o /path/to/out/range.png --from 1 --to 3 --step 0.25
```

```
duration 4
storyline[0]#intro  solid  -  edit [0, 1)  drawn [0, 1.2)  clip [0, 1)  sound -  speed 1  transition none
storyline[1]#demo  video  /path/to/recording.mov  edit [1, 4)  drawn [0.8, 4)  clip [0, 3)  sound [0.8, 4)  speed 1  transition frames/fade 0.4
storyline[1]#demo.connected[0]#ring  rect  -  visible [1.5, 2.4)  sound -  lane 1  parent storyline[1]#demo  animation frames/fade / - / frames/fade
storyline[1]#demo.connected[1]#note  title  -  visible [2.2, 3.4)  sound -  lane 1  parent storyline[1]#demo  animation none
storyline[1]#demo.connected[2]#badge  title  -  visible [1, 4)  sound -  lane 1  parent -  animation none
```

- `timeline` gives every storyline clip's edit range, drawn range and clip range, and every other clip's visible range on the sequence clock, with the ranges inside it whose frames no span of its motion covers, where it is left out. With `--json` it also gives each clip's instant, the map of the times it writes to sequence time and the pixels its coordinates are written in, and with `--at <t>` the media time of the frame each clip shows at t, drawn or not. It stops on what resolve stops on: an unknown preset, a clip that is never visible, a parent chain with a cycle. Fix those first.
- `still` draws frames at the instants you name, side by side with their times. Put one at each entrance, each edit point, the middle of each transition and the last frame.
- `sheet` given a document lays out a range of composite frames, as `still` draws them. Given a video or an image sequence, with its rate as `--fps`, `sheet` and `extract` read the frames shown at media times.
- Where a check needs numbers, `evaluate --at` prints every item drawn at that instant with its bounds and opacity, and `locate --at --point` says which clip drew a point of the output and which media pixel it shows.

Go back to step 2 until it holds.

### 4. Render the master and check it

```sh
frames render /path/to/work/edit.json -o /path/to/out/edit.mov
frames sheet /path/to/out/edit.mov -o /path/to/out/edit-sheet.png --step 0.5
```

The master is ProRes with PCM sound at full quality, in the sequence's colour space. It is what is kept and delivered from. A render made only to look at or hand over has no use for a master, and writes the delivery file alone with `-o /path/to/out/edit.mp4`, the same file `--deliver` writes. Lay it out with `sheet` and check it against [FRAMES-24](../spec/FRAMES-24/SPEC.md). A sheet is an SDR sRGB preview, so check the colours of a `display-p3`, `rec2020` or HDR master on a frame from `render --at`, which is written in the sequence's colour space ([FRAMES-26](../spec/FRAMES-26/SPEC.md#analysis-pictures)):

- the first frame is not black or empty, unless the storyline opens on a solid or on black media
- during a transition both pictures show, with the transition's motion
- an unparented connected clip plays its whole window across edit points
- a parented clip moves, scales and turns with its parent through its keyframes, clip motion and transitions, and a clip with `motion` stays on what it follows
- a time-remapped clip holds, reverses and ramps where its keys say
- a mask cuts and feathers where it names, and a track matte shows its clip only where the matte is
- keyframed values arrive at their keyframe times with their eases
- outlined text has round corners and no overlapping strokes
- the length matches the `timeline` duration to within one frame

A render that is slow says why in its report. `frames render /path/to/work/edit.json -o /path/to/out/edit.mov --report /path/to/out/edit-run.json` writes the time of each stage. The seven stages from `resolve` to `draw` less the two of `readAhead`, the two of `waiting` and `other` add up to `seconds`, so the largest of them is where the run went. The nine of `stages` themselves add up to more than `seconds`, since each is summed over the threads that run it and the decoder and the encoder work beside the render. The decoder reads a video's next frame ahead while the render draws, and that reading is in `decode` and `workingConversion` and in `readAhead`, beside the render; `waiting.decoder` is the part of it the render waited for. A large `decode` or `workingConversion` points at a medium: its entry in `media` says how it was read, and a `reopened` count near its `framesRead`, or `framesDecoded` far above `framesRead`, means the edit jumps around in it (a reversed or time-remapped clip, or one cut back and forth), and each jump opens a reader on it again. A reader opened inside a file decodes from the key frame before the frame asked, and those frames are not in `framesDecoded`, so a high `reopened` costs more than the counts beside it show. A video of more frames a second than the sequence also has `framesDecoded` above `framesRead`, since the frames between the ones shown are decoded on the way to the next. A large `draw` is the renderer's own drawing, with the reading of media left out. A large `waiting.encoder` means the encoder holds the render up: `outputConversion` and `encode` run beside it for each file, and `hardware` says whether a hardware encoder wrote it. `cores` is `cpuSeconds` over `seconds`, the cores busy on average, and is well below 1 for a run that mostly waits on the GPU, a hardware encoder or the system's decoder, whose work is not the process's processor time. `peakMemory` is the most memory the system saw the process hold, and `memory.peak` the most the run's budget counted of what it limits (`--memory`): two measures of different things, so neither is expected to match or to stay under the other. The limit also bounds how many videos keep a reader open at once, and a high `refused` of `readers` in `memory` beside a high `reopened` means videos took turns for want of room: on a machine with memory to spare, a larger `--memory` keeps more of them open and the render takes less time.

Play it and listen as well: overlapping sounds mixed at their volumes, crossfades at transitions without a dip, fades where they are written. Then check what the form's guide asks, when the edit follows one.

### 5. Deliver

```sh
frames render /path/to/work/edit.json -o /path/to/out/edit.mov --deliver /path/to/out/edit.mp4
frames transcode /path/to/out/edit.mov -o /path/to/out/edit-small.mp4 --quality low --max 1280
frames transcode /path/to/out/edit.mov -o /path/to/out/edit.m4a
```

`--deliver` writes an `.mp4` from the same frames in the same step as the master, at the video level `transcode --quality high` writes: H.264 for an SDR colour space and HEVC Main 10 for an HDR one. It goes with a `.mov` only, and `render` to an `.mp4` writes that file without a master. `transcode` writes a delivery file from a master, an image or a sound: H.264 or HEVC (`--codec hevc`) for video, the sound alone as `.m4a`, and JPEG, HEIC or PNG for an image, at `--quality high`, `medium` (the default) or `low`, with `--max` capping the longer side. It prints the ratio to the source. HEVC looks slightly better than H.264 at the same level, and some browsers cannot play it, so H.264 is the default in an SDR colour space. An HDR file is HEVC Main 10, since H.264 holds 8 bits. The output keeps the source's colour space, and `--color-space` names another.

### 6. Reuse a render as media

A rendered master is media like any other file ([FRAMES-3](../spec/FRAMES-3/SPEC.md)). A piece rendered once (an intro, a background plate, an effect baked by a tool) comes into the next edit as a file, and is not drawn again:

```json
{ "id": "intro", "kind": "media", "media": "/path/to/out/intro.mov" }
```

`render --at` writes one frame as a PNG, for a poster frame or a still to use elsewhere. A sequence document may also be named as media directly, where it plays as a compound clip and is drawn again with the edit.

## Writing a guide

A guide is a form's `guide.md`, read by people and agents, not by frames. A form's edits differ in how many clips, titles and shapes they hold, so a form is taught, not templated, and the guide is where its judgement is written down ([FRAMES-25](../spec/FRAMES-25/SPEC.md)). It holds:

| Section | What it says |
| --- | --- |
| What it is for | who watches the result, and where (a phone held upright, a conference screen, a product page) |
| Theme | the form's theme, what it changes from the base theme, and why |
| Format | size, frame rate, conform, and how its recurring pieces (a title card, a lower third, an end card) are built from titles, shapes and templates |
| Rules | for text, cuts, sound and length, each with a one-line reason |
| Presets | which to use and which not to, with the reason |
| Example | a document that runs once its paths are changed, and which files the paths stand for |

Write each rule so a reader can check it on the result and knows why it holds:

- Checkable: "A subtitle line holds at most 21 Korean characters, since a phone held upright shows no more at the subtitle size."
- Not checkable: "Keep subtitles short."

A rule without a reason gets broken the first time it is in the way, and a reason without a rule cannot be checked. Give both.

Keep the guide to what the form decides. How a key works belongs in the specification, and a technique that serves any form belongs in a how-to. What a guide says binds only edits made from that form.

The example is a document in `examples/`. It names its media by absolute placeholders under `/path/to/`, and the guide says which files they stand for ("`/path/to/interview.mov` is one camera on the speaker, at least 30 seconds"). Check it with `timeline` and `still` whenever frames or the pack changes. How a form is laid out as a pack is in [PACK.md](PACK.md#a-form).

## Writing a how-to

A how-to is `document/howto/<name>.md`, or `howto/<name>.md` in a pack. It teaches a technique that belongs to no form: a motion graphic, an effect beyond the filter ops, a caption track from a transcript. It has no theme and no example of its own, since the form that uses it brings both. Making material outside frames is a how-to.

A how-to shows the steps with real commands, says what frames expects of the material (size, frame rate, alpha, how files are named), and shows the document fragment that brings it in. See [motion graphics](howto/motion-graphics.md), [effects](howto/effects.md) and [text on a path](howto/text-on-a-path.md).

## Writing a tool

A tool is a program a pack carries that gives a document or values to write in one, the tools layer of [FRAMES-25](../spec/FRAMES-25/SPEC.md#layers): it decides values by reading media and what frames reports, and writes them into the document before resolve, so nothing of it runs while a result is made. It cuts silence out of an interview, cuts B-roll to the beats of a track, places captions from a transcript, translates titles, or bakes an effect frames has no op for. frames has no tool API: a tool reads what frames reports ([FRAMES-23](../spec/FRAMES-23/SPEC.md)) and writes JSON. How a pack carries a tool, its `tool.json` and its name, is in [PACK.md](PACK.md#a-tool).

- `frames <pack>/<name>` runs the tool `<name>` of the pack `<pack>`, with the global options frames was given first and then the arguments written after the name, unchanged. Standard input, output and error pass through, and frames exits with the tool's exit code.
- frames sets `FRAMES_EXECUTABLE` to the path of the frames executable that runs the tool. The tool runs that executable for every frames command it needs, so the tool and the commands it runs are one frames.
- It finds clips by `id` and with `timeline --json`, which also gives the sequence time a clip's values take effect at and the pixels they are written in, the frame a clip shows at any sequence time with `timeline --at`, where things are with `evaluate` and `locate`, and what is drawn with `still`, `extract` and `sheet`. All of these take the document itself, so what it sees is what frames draws from the same resolve.
- A tool that finds something in a picture, a tracker or a recognizer, reads the medium through frames and decodes none itself: the media time of every frame from `probe --frames --json`, and the picture of every frame of a range from the stream of `extract <source> - --step frame`, read from a pipe, each carrying its media time, read with `--color-space` in the colour space the clip's `colorSpace` names, and a page's with the `scale` that takes what it finds back to the page's points. So a rectangle, a position or a quad it gives lies in the media pixels of the frame frames draws at that media time. `tracking/track` and `ocr/recognize` are written so, and give their results as motion data and rectangles ([FRAMES-25](../spec/FRAMES-25/SPEC.md#tools)).
- A tool that gives a document writes it to standard output, and `timeline` checks the result like any other document. Tools chain: `frames studio/autocut /path/to/interview.json | frames studio/captions - | frames render - -o /path/to/out/interview.mov`.
- It keeps what it knows about a clip in the clip's `metadata`, which frames does not read: which tool added the clip and why.
- Its version is its pack's `version`, and the frames it is written for is its pack's `engine`, which frames checks before it runs the tool.
- It acts before resolve, and frames runs it only when a command names it. What must act while frames renders is a role or a provider, so a resolved document stays enough to make the result again.
- A tool that fills requests fills those whose `tool` is its own name, `<pack>/<name>`, and leaves every other request as written, so tools chain in any order their arguments allow ([FRAMES-25](../spec/FRAMES-25/SPEC.md#requests)).
- A tool that must be sure of what is drawn (one that keeps captions clear of other text on screen, or one that covers a region) resolves the document once with `frames resolve`, checks that resolved document with `evaluate`, `still` and `extract`, and passes it on to be rendered. It does not read or change the resolved document, whose form is frames' own. Only frames commands take a resolved document, so such a tool runs last in a chain, and a chain has one.

### A minimal tool

`mine/number`, the tool `number` of the pack `mine`, puts `1/3`, `2/3`, ... in the top right corner over each storyline clip. It reads the edit ranges from `timeline --json` and adds one title per storyline clip to `clips`. It needs `jq`.

```
mine/
  pack.json
  tools/number/tool.json
  tools/number/number
```

`pack.json` holds the version of frames the pack is written for, the one key a pack needs ([PACK.md](PACK.md#what-is-in-a-pack)):

```json
{ "engine": "^0.1" }
```

`tools/number/tool.json` gives what `frames packs mine` shows and the file that is run:

```json
{ "description": "Puts 1/3, 2/3, ... in the top right corner over each storyline clip", "run": "number" }
```

`tools/number/number`, an executable file:

```sh
#!/bin/bash
# number: puts "1/3", "2/3", ... in the top right corner over each storyline clip of a sequence.
# Usage: frames [global options] mine/number <document.json | ->
set -eo pipefail

# frames passes its global options first, then the arguments written after the name.
document=${!#}
options=("${@:1:$#-1}")
frames=${FRAMES_EXECUTABLE:?run it as frames mine/number}

# The document is read twice, by frames and by jq, so keep it in a file.
input=$(mktemp)
trap 'rm -f "$input"' EXIT
if [ "$document" = "-" ]; then cat > "$input"; else cat "$document" > "$input"; fi

"$frames" "${options[@]}" timeline - --json < "$input" |
jq --slurpfile document "$input" '
    (.storyline | length) as $count
    | $document[0] + { clips: (($document[0].clips // []) + [
        .storyline | to_entries[] | {
            at: .value.edit,
            kind: "title",
            text: "\(.key + 1)/\($count)",
            style: "subtitle",
            placement: "top-right",
            animation: "none",
            lane: 9,
            metadata: { by: "mine/number", clip: (.value.id // .value.place) }
        } ]) }'
```

```sh
chmod +x /path/to/mine/tools/number/number
frames install /path/to/mine
frames mine/number /path/to/work/edit.json > /path/to/work/numbered.json
frames timeline /path/to/work/numbered.json
frames mine/number /path/to/work/edit.json | frames still - --at 0.5,1.5,3 -o /path/to/out/numbered.png
```

```
duration 4
storyline[0]#intro  solid  -  edit [0, 1)  drawn [0, 1)  clip [0, 1)  sound -  speed 1  transition none
...
clips[0]  title  -  visible [0, 1)  sound -  lane 9  parent -  animation none
clips[1]  title  -  visible [1, 2)  sound -  lane 9  parent -  animation none
clips[2]  title  -  visible [2, 4)  sound -  lane 9  parent -  animation none
```

What it relies on:

- `timeline --json` gives each storyline clip's `edit` range as `[start, end)` in sequence seconds, which is the clock of a sequence clip's `at`, so the range goes straight into the title.
- The global options are passed on to the frames it runs, so `frames --theme <pack>/<name> mine/number /path/to/work/edit.json` reads the timeline under that theme.
- Each added title says in `metadata` which tool added it and for which clip, so a later run, or another tool, can find and replace them.

## Editing without changing what is shown

An edit (a blade, a trim, a ripple delete, a move) is a document in and a document out, since frames keeps no state between commands for an edit to act on. You or a tool write it, and `timeline` checks the result like any other document. An edit that only restructures, such as a blade, leaves every frame as it was when it keeps these rules ([FRAMES-25](../spec/FRAMES-25/SPEC.md)).

A blade through a storyline clip:

- **Ids.** The first part keeps the clip's `id`, and the others take new ones.
- **Keyframes.** Every part keeps all the clip's keyframes, its `timeRemap` included. They are on its clip time, which a blade does not change.
- **Transitions and fades.** The incoming `transition` and `fadeIn` stay on the first part, and the `fadeOut` goes to the last.
- **The cut.** Every later part takes `"transition": "cut"`, so a theme's default transition does not play at the edit point.
- **Connected clips** go with the part that holds their start. On a video or other timed media their `at` and keyframes do not change. One without `at` first takes its storyline clip's edit range in clip time as `at` (`[in, out]` of the clip before the blade), since it would otherwise span only the part it goes with.
- **`parent` and `trackMatte`.** A `parent` or a track matte's `clip` that named the bladed clip names the part its own clip goes with.
- **Parented connected clips across the cut.** A connected clip parented to the bladed clip whose window crosses the cut is copied onto each part. Each copy is parented to its part, its window is cut at the edit point, and its exit is turned off before the cut and its entrance after it, each copy keeping the clip's preset and its loop: `{ "preset": "frames/fade", "exit": "none" }` and `{ "preset": "frames/fade", "entrance": "none" }`, or `{ "exit": "none" }` and `{ "entrance": "none" }` for a clip that plays the default animation. A copy that wrote only `entrance` and `exit` would take its loop from the default. A parent outside its window holds the transform it has at the window's edge ([FRAMES-10](../spec/FRAMES-10/SPEC.md)), so a copy left on one part would freeze there instead of following the picture.
- **Still and solid clips.** Their clip time counts from their own start, so every part after the first moves its own keyframes, and the `at` and keyframes of its connected clips, back by where that part starts.
- **Ripple.** After a trim or delete that closes the gap, later storyline clips and what is connected to them move by themselves. Every later sequence clip in `clips`, which is on the sequence clock, moves its `at` and its keyframes by the same amount.

### A blade, worked

Before: a recording after a title card. It comes in with a dissolve, pushes in slowly, and fades out. A rect parented to it rings `Total` and fades in and out, a note parented to it points at the line, and a `DEMO` tag spans the whole clip.

```json
{ "kind": "sequence",
  "format": { "size": [1280, 720], "fps": 30 },
  "storyline": [
    { "id": "intro", "kind": "solid", "color": "#111827", "duration": 1 },
    { "id": "demo", "kind": "media", "media": "/path/to/recording.mov", "in": 0, "out": 3,
      "transition": "frames/fade", "fadeOut": 0.5,
      "keyframes": [ { "at": 0, "scale": 1, "ease": "ease-in-out" }, { "at": 3, "scale": 1.1 } ],
      "connected": [
        { "id": "ring", "at": [0.5, 1.4], "parent": "demo", "kind": "rect", "area": [150, 377, 196, 42],
          "stroke": { "paint": "#F59E0B", "width": 4 }, "radius": 6, "animation": "frames/fade" },
        { "id": "note", "at": [1.2, 2.4], "parent": "demo", "kind": "title", "text": "Shipping is added here", "style": "subtitle",
          "anchor": "top-left", "position": [420, 380] },
        { "id": "badge", "kind": "title", "text": "DEMO", "style": "subtitle", "placement": "top-right" } ] }
  ] }
```

After a blade at clip second 1 of `demo`, which is sequence second 2:

```json
{ "kind": "sequence",
  "format": { "size": [1280, 720], "fps": 30 },
  "storyline": [
    { "id": "intro", "kind": "solid", "color": "#111827", "duration": 1 },
    { "id": "demo", "kind": "media", "media": "/path/to/recording.mov", "in": 0, "out": 1,
      "transition": "frames/fade",
      "keyframes": [ { "at": 0, "scale": 1, "ease": "ease-in-out" }, { "at": 3, "scale": 1.1 } ],
      "connected": [
        { "id": "ring", "at": [0.5, 1], "parent": "demo", "kind": "rect", "area": [150, 377, 196, 42],
          "stroke": { "paint": "#F59E0B", "width": 4 }, "radius": 6,
          "animation": { "preset": "frames/fade", "exit": "none" } },
        { "id": "badge", "at": [0, 3], "kind": "title", "text": "DEMO", "style": "subtitle", "placement": "top-right" } ] },
    { "id": "demo-2", "kind": "media", "media": "/path/to/recording.mov", "in": 1, "out": 3,
      "transition": "cut", "fadeOut": 0.5,
      "keyframes": [ { "at": 0, "scale": 1, "ease": "ease-in-out" }, { "at": 3, "scale": 1.1 } ],
      "connected": [
        { "id": "ring-2", "at": [1, 1.4], "parent": "demo-2", "kind": "rect", "area": [150, 377, 196, 42],
          "stroke": { "paint": "#F59E0B", "width": 4 }, "radius": 6,
          "animation": { "preset": "frames/fade", "entrance": "none" } },
        { "id": "note", "at": [1.2, 2.4], "parent": "demo-2", "kind": "title", "text": "Shipping is added here", "style": "subtitle",
          "anchor": "top-left", "position": [420, 380] } ] }
  ] }
```

- `demo` keeps its id, the dissolve in and the start of the media. `demo-2` takes the rest, the `fadeOut`, and a `cut` in. Both keep the push in, whose keyframes are on clip time, so the scale runs on across the edit point without a jump.
- The ring is parented to `demo` and crosses the cut, so each part gets a copy parented to it, with its window cut at clip second 1: `ring` from sequence second 1.5 to 2, `ring-2` from 2 to 2.4. Its fade in stays on the first and its fade out on the second.
- The note starts at clip second 1.2, inside `demo-2`, so it goes there with the same `at`, and its parent becomes `demo-2`.
- The tag had no `at`, so it first takes `demo`'s edit range in clip time, `[0, 3]`, and stays on `demo`. Unparented, it plays its whole window across the edit point.
- A document that holds requests is bladed after `ocr/find-text` and `tracking/follow` have filled them with rectangles and motion data, since a static area request is searched on the frame its clip starts on and one in a keyframe on the frame that keyframe shows, and a motion request's target is tracked from the frame that target is written on, and `ring-2` starts at the edit point and not at clip second 0.5.

Check that nothing moved: `timeline` gives the same duration and the same visible ranges, and `still` at the same instants draws the same frames.

```sh
frames timeline /path/to/work/after.json
for t in 0.9 1.5 1.75 1.99 2 2.1 2.3 2.39 3 3.7 3.99; do
  frames still /path/to/work/before.json --at $t -o /path/to/work/before.png > /dev/null
  frames still /path/to/work/after.json --at $t -o /path/to/work/after.png > /dev/null
  cmp -s /path/to/work/before.png /path/to/work/after.png && echo "$t same" || echo "$t differs"
done
```

The instants cover the dissolve, the ring's entrance, the frames on each side of the edit point, the ring's exit, the note and the fade out. Every one should print `same`.

A blade through a solid works the same way, except that every later part moves its own keyframes, and the `at` and keyframes of its connected clips, back by where it starts. A 2 second title card bladed at 0.5, with a subtitle connected at `[1, 1.8]` that slides down:

```json
{ "id": "card", "kind": "solid", "color": "#111827", "duration": 0.5,
  "connected": [ { "id": "head", "at": [0.2, 1.8], "kind": "title", "text": "Checkout", "style": "title" } ] },
{ "id": "card-2", "kind": "solid", "color": "#111827", "duration": 1.5, "transition": "cut",
  "connected": [
    { "id": "sub", "at": [0.5, 1.3], "kind": "title", "text": "now with shipping", "style": "subtitle",
      "keyframes": [ { "at": 0.5, "position": [640, 420] }, { "at": 1.3, "position": [640, 520] } ] } ] }
```

The heading starts on `card` and stays there with its window unchanged. The subtitle starts on `card-2`, so its `at` and keyframes move back by 0.5, where `card-2` starts.

## Practical notes

These are not contract, but help whoever writes documents.

- OCR confuses similar characters (`0` and `O`). Read the `ocr/recognize` output before writing a rectangle or a request for `ocr/find-text`, and name it by a part of the line that is less confusable, plus `nth`.
- A rectangle read on one frame while the screen is still moving lands where the text was on that frame. Read it after the screen settles, or track the text with `tracking/track`.
- A shape found on one screen stays where that text was. When the recording changes screens, end the shape at the change, or start another on the new screen.
- A crop around text has the shape of the text, not of the frame. The default `conform` of `fit` grows it to the frame's shape, and where that reaches past the picture's edge the frame stays empty. A crop that zooms in on text near an edge takes `"conform": "fill"`, which cuts the crop to the frame's shape. An `ocr/find-text` request with `"aspectRatio"` set to the ratio of the clip's box writes a crop of that shape inside the picture, which fills the box under either conform.
- `still` and `sheet` draw a time label over the top left of each frame. To see what lies under it, write that frame with `render --at`, which draws no label.
- `evaluate` gives each item's `bounds` and `opacity` bottom first, so a clip that does not show because another covers it can be found from the items above it.
- PNG is lossless and does not shrink when written again. Use JPEG or HEIC for smaller stills.
