# tracking/follow

`tracking/follow` is a tool of the pack `tracking` ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#tools)): it takes a document whose clips' `motion` may hold a request for it, a target to be tracked through the motion's media, and gives the same document with each of those requests filled with motion data made from the samples [`tracking/track`](../track/README.md) prints for it, so once every request in it is filled the result is a plain frames document that any frames command takes.

The clip follows its target: its motion moves it as the target moves through the media.

```sh
frames tracking/follow /path/to/edit.json | frames render - -o /path/to/out/edit.mp4
```

frames takes a clip's `motion` as motion data `{time, spans}` alone ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#motion-data)), and `tracking/track` tracks a rectangle or a quadrilateral in a video or an image sequence and prints that data for the frames it tracked it on. This tool joins the two: it reads only frames' machine output (`timeline --json`, `timeline --at <t> --json`, `timeline --nested <place>`, `probe --frames --json`) and what `tracking/track` prints, never a resolved document, and links no frames code. A target named by its text on screen is the clip's own `area` holding a request for [`ocr/find-text`](../../../ocr/tools/find-text/README.md), which runs first:

```sh
frames ocr/find-text /path/to/edit.json | frames tracking/follow - | frames render - -o /path/to/out/edit.mp4
```

## Running it

It is a Python 3 script that uses the standard library alone, in the tool's directory of the pack `tracking`, `packs/tracking/tools/follow/` in the frames repository, with the module `tool_support.py` it imports beside it: the code the Python tools of the repository's packs share, which `source/tracking/build.sh` copies there from `source/tool-support/python/` when it builds `tracking/track`. It is installed with its pack, with `frames install` once `tracking/track` is built ([FRAMES-17](../../../../spec/FRAMES-17/SPEC.md#packs)), so the tracker it runs is in the same pack wherever it is. `frames tracking/follow` runs it with `FRAMES_EXECUTABLE` set to the frames that runs it, which it runs for every frames command it needs, `tracking/track` among them, so the tool, the tracker and the commands they run are one frames. The pack's `engine` is the frames it is written for, which frames checks before it runs the tool. Run by anything but frames, a document that holds a request for it stops, since `FRAMES_EXECUTABLE` is not set.

```
frames [global options] tracking/follow <document.json | -> [--tracker <name>] [--min-confidence <c>] [--below-confidence continue|stop] [--report <report.json>]
```

- The global options written before `tracking/follow` are frames' own (`--theme`, `--decoder`, `--renderer`, `--mixer`, `--encoder`, `--shaper`, `--memory`), which frames gives the tool before its arguments ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#tools)). The tool passes them unchanged to every frames command it runs, and `tracking/track` passes them on to the frames commands it runs in turn, so every command of a run reads the document and its media with one theme, one decoder and one budget of memory. A tracker is no option of frames: it is `tracking/track`'s, and the tool takes it as its own `--tracker`.
- `<document.json>` is an absolute path, or `-` for standard input. The document is printed to standard output, and a stop prints `tracking/follow: <reason>` to standard error and exits with 1. Where a command it runs fails, the reason is the command line it ran, with the global options it passed, and what that command printed. An empty standard input, as a tool before it in a pipe that failed leaves it, stops with `tracking/follow: standard input is empty, so there is no document to read`.
- `--tracker <name>` is the tracker of the run: every `tracking/track` command of a request that names no `tracker` runs with `--tracker` and that name ([The requests](#the-requests)). Without it those commands take no `--tracker`, and `tracking/track` tracks with its own default.
- `--min-confidence <c>` and `--below-confidence continue|stop` are given as they are to every `tracking/track` command of the run: the least confidence a frame tracked is taken to bear out the target's place with, and what a frame tracked below it does ([tracking/track](../track/README.md)). Without them those commands take neither, and `tracking/track` takes its own defaults, a least of 0.91 and `continue`. With `stop` the first frame tracked below the least ends the walk in its direction, so it and the frames past it are lost.
- A target lost on a frame asked does not stop the tool: it prints one line for that request to standard error, prints the filled document and exits with 0 ([Where a target is lost](#where-a-target-is-lost)). So do frames tracked with a confidence below the least: one more line for that request, and the document is printed ([Frames tracked with a low confidence](#frames-tracked-with-a-low-confidence)).
- `--report` writes what was asked, tracked and lost, and the frames tracked with a low confidence, to a `.json` file, so a filled document can be traced back to the frames each motion came from. The path is absolute and ends in `.json`, compared ignoring case, and another path, or the document's own, stops before the document is read. The report is written before the document is printed, and a stop writes none.

The report is `{"tracking/follow": "<version>", requests}`: its first key is the tool's name set to its version, the `version` of its pack, as frames' machine output names its command ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#machine-output)), and `requests` holds each request filled, in the order of the document, as `{place, request, media, time, asked, tracked, lost, lowConfidence}`: the place of the clip, as the tool's messages name it, the request as written, the motion's media, the path `tracking/track` is given, the media time of the reference frame, `asked`, the `[first, last]` of `motion` in the clip's `timeline` entry, `tracked`, the runs of frames the target was tracked on, `lost`, the runs of the frames asked it was lost on, and `lowConfidence`, the runs of frames tracked with a confidence below the least. A run is `[first, last]`, the media times of its first and its last frame as `probe --frames` gives them, and the runs of each list are in time order. `tracked`, `lost` and `lowConfidence` are what the tracker found, whatever the request's `gaps` writes over the frames between two runs:

```json
{
  "tracking/follow": "0.1.0",
  "requests": [
    { "place": "storyline[0]#shot.connected[0]#box",
      "request": { "tool": "tracking/follow", "target": "area" },
      "media": "/path/to/shot.mp4", "time": 0.4,
      "asked": [0, 2.96], "tracked": [[0, 2.96]], "lost": [], "lowConfidence": [] }
  ]
}
```

A target tracked over every frame asked has one run that covers `asked`, and `lost` is empty. A target tracked on every frame with a confidence at or above the least has `lowConfidence` empty.

## The requests

A request is a hole a tool fills ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#requests)): an object with the key `tool`, which names the tool, and that tool's arguments beside it. This tool fills the requests whose `tool` is `tracking/follow`, standing as a clip's `motion`:

```json
"motion": { "tool": "tracking/follow", "target": "area" }
"motion": { "tool": "tracking/follow", "target": [150, 194, 132, 92] }
"motion": { "tool": "tracking/follow", "target": { "clip": "outline" } }
"motion": { "tool": "tracking/follow", "target": "area", "parts": ["position"] }
"motion": { "tool": "tracking/follow", "target": "cornerPin", "tracker": "planar" }
"motion": { "tool": "tracking/follow", "target": "area", "keyframes": [ { "at": 3.2, "target": [400, 200, 132, 92] } ] }
"motion": { "tool": "tracking/follow", "target": "area", "keyframes": [ { "at": 3.2, "target": [400, 200, 132, 92] } ], "gaps": "hold" }
```

A clip's motion moves it with something in the motion's media ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#the-motions-media)). The tool tracks that thing from one frame, the **frame the target is written on**, where the clip stands as written, and on every other frame the clip moves as that thing moved from there. That frame is the one the clip's instant shows (where the clip starts, or a storyline clip's `in`), and where the named key is keyframed, the one its first keyframe shows, as `frames timeline` reports them ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#a-clips-times-and-spaces)). It becomes the reference frame of the motion data written, the frame its `time` names ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#the-motion)). The target and the clip's values are written on it. So a request says what is tracked, and may say which parts of its motion the clip takes, which tracker tracks it, where the target is again after the tracker loses it, and what the frames between two runs tracked are written as. A request holds `tool`, `target`, `parts`, `tracker`, `keyframes` and `gaps` alone, and any other key stops.

- `target`, required: **what is tracked**, a box around the thing on that frame. It is the name of one of the clip's own keys, `area`, `cornerPin`, `crop` or `mask`, whose value is that box, or an area `[x, y, w, h]` written in the request. Either is in the media pixels of the motion's media, as the clip's `timeline` entry reports the space each key is written in: `space` for an area and a corner pin, `ownSpace` for a crop and a mask. It can also name a clip of the same sequence, `{"clip": "<id>"}`, whose box is what is tracked, wherever that clip lies.
- `parts`, optional: **which parts of the motion the clip takes**, a list of distinct names drawn from `position`, `scale` and `rotation`. Without it each sample is as tracked, so the clip takes the whole motion ([The motion data written](#the-motion-data-written)). With it, each sample writes scale 1 where `scale` is not listed, rotation 0 where `rotation` is not, and the reference frame's position where `position` is not, so the motion keeps only the parts listed, since only the ratio of a scale and the difference of a rotation to the reference frame's move anything ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#the-motion)). The reference frame's position is the centroid of the target there, so a motion without `position` turns and scales the clip about that point, where the target is written. With `parts` no quad is written, even with all three parts listed, so a clip with a corner pin follows the parts as a similarity and not the plane. `"parts": ["position"]` keeps a label upright and at its size while it follows the target, and `"parts": ["rotation"]` turns a dial with the target where it stands.
- `tracker`, optional: **which tracker tracks the target**, the name `tracking/track` takes in `--tracker`, `point` or `planar` ([tracking/track](../track/README.md)). The request's `tracking/track` commands run with `--tracker` and that name in the place of the tracker of the run, so one run tracks a label's target with `point` and a screen with `planar`. Without it the target is tracked by the tracker of the run, and where the tool is given none, by `tracking/track`'s default. The tool keeps no list of names: `tracking/track` owns them, and a name it does not know stops with the command line run and what it printed. `parts` takes its parts of the motion whichever tracker tracked it.
- `keyframes`, optional: **where the target is again**, since a tracker stops where it loses its target, behind another thing or off the frame, and cannot say what on a later frame is that target, and whoever wrote the request can. It is a list, at least one, of `{"at": t, "target": ...}`, both keys required and no other key, in the form of a clip's keyframes ([FRAMES-4](../../../../spec/FRAMES-4/SPEC.md)). `at` is a time on the clip's clock, as the `at` of the clip's own keyframes is, carried to sequence time by the `clock` `timeline` reports, and `target` is where the target is on the frame the motion's media shows there: an area `[x, y, w, h]` or four points `[x, y]` (top left, top right, bottom right, bottom left) in the media pixels of the motion's media, or a clip `{"clip": "<id>"}`, whose box at that time is taken as a request's clip target is at its own. The target is then written on several frames of the media, the reference frame and each keyframe's. From each it is tracked back to the one written before it in media time and on to the one written after it, and from the first and the last to the first and the last frame asked, and a frame tracked from two takes its sample from the nearer of them in media time, the earlier where both are as near, so a written frame holds its written target and the frames about it are those tracked from it. The frames between two of them that neither reaches lie between two runs, and `gaps` says what they are written as. The reference frame stays the one the clip's instant shows, so the clip's own values are written as without `keyframes`. A keyframe that shows a frame outside the first and the last frame asked stops, and so does one that shows the reference frame or another keyframe's, since a frame holds one target.
- `gaps`, optional: **what the frames between two runs tracked are written as**, one of `hide`, `hold` and `interpolate`, and `hide` without it. A run is a run of frames tracked with no frame of the media between them, and a gap is the frames between two runs ([Where a target is lost](#where-a-target-is-lost)).
  - `hide` writes each run as a span of its own, so no span covers the gap, and frames leaves a connected or sequence clip out there and shows it again where the next span starts, and stops on a storyline clip whose edit range shows the gap ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#where-no-span-covers)): `"gaps": "hide"`.
  - `hold` joins two runs into one span, with a sample on the last frame of the gap, its time as `probe --frames` gives it, that repeats the last sample before the gap, so the clip stands still over the gap where the target was last tracked and goes on from where it is tracked again: `"gaps": "hold"`.
  - `interpolate` joins two runs into one span with no sample between them, so the motion moves straight across the gap, its position, scale, rotation and each corner of its quad linear in media time ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#the-motion)): `"gaps": "interpolate"`. With a corner pin's quads, a quad between the two that end a long gap can be one that is not strictly convex, or one mirrored from the reference frame's, though each end is a quad tracked, and frames stops on it at `resolve`, naming the span and the media time of the frame ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#motion-data)), as `storyline[0]#laptop.connected[0]#screen.motion.spans[0] (span): the quad at media time 2.12 is not strictly convex`. The answer is `hide` or `hold`, or a keyframe of the request in the gap, so the target is tracked across it.
  - The frames before the first run and after the last are written in no mode, since no run lies beyond them to end a hold or an interpolation, so no span covers them whatever `gaps` says.

**A worked example.** A shot shows a card that slides right, and a green box is to stay on the card from 0.4 seconds.

1. Find the frame: the box starts at 0.4 seconds, so the frame the shot shows there is the one it is written on. `frames extract /path/to/shot.mp4 /path/to/out/frames --from 0.4 --to 0.44` writes that frame, the one frame from 0.4 seconds up to the next, as a PNG, in the shot's pixels.
2. Write the box over the card on that frame, in that frame's pixels: the card's top left corner is at 150, 194 and it is 132 by 92, so the box's `area` is `[150, 194, 132, 92]`.
3. Name the box as the target: `"motion": { "tool": "tracking/follow", "target": "area" }`.

The tool tracks the card from that frame backwards and forwards, and writes what it found as the box's `motion`. On the frame at 0.4 seconds the box is where it is written, and on every other frame it is where the card went. Where the card also turns and grows, a label above it whose request writes `"parts": ["position"]` goes where the card's centre goes and stays upright at the size it is written.

- A target written beside the clip's own keys, `"target": [x, y, w, h]`, makes the clip follow a thing other than its box, as a title written beside the card moves with it. It is written on the same frame, the one the clip's instant shows.
- A target key filled by `ocr/find-text` is found on the frame the clip's instant shows, and a keyframe's on the frame that keyframe shows, so the motion starts from the rectangle found on its own frame. A motion from any other frame is motion data written by `tracking/track` or another tool ([Alternatives considered](#alternatives-considered)).
- A key the clip does not write stops, and so does one that is not in the media pixels of the motion's media (a title's mask, written in its text box).
- A key named as the target that still holds a request stops, naming that request, since the target is the value it finds: run that tool first. A target that is itself a request stops, since a request's arguments are values: write the request in the clip's own key and name the key.
- A target that names `mask` is tracked as the rectangle that bounds every one of the clip's masks on that frame, as `timeline --at` reports where each lies (`masks`), carried into the media pixels of the motion's media. So a mask placed by its size, a path mask and a keyframed mask are tracked by what they cover there, without feather.
- A keyframed target key is the value of its first keyframe, the one at the earliest `at` and, of those written at that `at`, the one written last, which the key takes there.
- A corner pin is tracked from its quadrilateral, its four points in their order, with `tracking/track --quad`, so with the planar tracker, `"tracker": "planar"` or `--tracker planar`, it is tracked in perspective and drives the corner pin ([FRAMES-27](../../../../spec/FRAMES-27/SPEC.md#a-corner-pin-with-motion)). A corner pin with a point that names a clip area stops.
- A clip target `{"clip": "<id>"}` is what the clip with that `id` covers on that frame: its `box.quad` in `timeline --at` at the clip's instant, carried into the media pixels of the motion's media by H(`quad` → `rect`) of the clip whose media it is, as `timeline --at` reports both, and given to `tracking/track --quad`, so a box turned, scaled or on a corner pin is tracked as the quadrilateral it covers. The clip named is any clip of the same sequence with a box, in output pixels, parented to another clip or the clip that writes the request itself, and nothing is written on it: only the clip that writes the request takes the motion data. An `id` no clip of the sequence has, a clip without a box (an adjustment clip, a solid, an audio clip), and a box the clip whose media is the motion's media takes to no area at that instant stop. A clip target holds `clip` alone, and takes no `padding`: a target larger than a clip is written as an area.
- A `parts` that is no list, is empty, holds a name other than `position`, `scale` and `rotation` or one twice, stops, naming `motion.parts`.
- A `tracker` that is no string or is empty stops before frames runs, naming `motion.tracker`.
- A `gaps` other than `hide`, `hold` and `interpolate` stops, naming `motion.gaps`.
- A request for this tool anywhere but a clip's `motion` stops.
- Motion data, and a request for any other tool, are left as written, so this tool and another chain in either order where neither needs a value the other finds.

## The motion data written

The motion data's `time` is the media time of the reference frame, and its spans hold one sample for each frame tracked, as `tracking/track` computes it ([tracking/track](../track/README.md#the-output)): `position` the centroid of the target's quad on the frame, and `scale` and `rotation` those of the similarity fitted by least squares from the target's quad on the reference frame to it.

- A frame tracked from a keyframe's target is computed so too, against the target on the reference frame, so the motion goes on from one written frame to the next with no rule of its own: its quad is the quad `tracking/track` printed where the tracker measures one, and otherwise the keyframe's target carried by the motion of its own walk from the keyframe's frame, and its sample is the centroid of that quad and the similarity fitted from the reference frame's target to it.
- Each rotation is taken by whole turns to the one nearest the rotation of the sample beside it towards the reference frame, across every frame joined, so a target that turns past half a turn goes on turning as a span interpolates.
- A sample holds the frame's quad only where the clip writes a `cornerPin`, on the clip or in a keyframe, the request has no `parts`, and the tracker measures one, which `tracking/track` prints with `--tracker planar`. So the planar tracker drives a corner pin in perspective, and the motion data of a clip without a corner pin holds no quad, which frames would stop on, since only a corner pin takes the perspective a quad holds ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#motion-data)). The tool gives `tracking/track` the same command for a clip with a corner pin and one without.
- The samples of neighbouring frames of the media are one span, and `gaps` writes the frames between two runs ([The requests](#the-requests)).

## Where it works

Every fact the tool acts on is in a report of a copy of the document with a value in the place of every request, its own and every other tool's, since frames takes none: no `motion` where a motion request stands, and a placeholder rectangle where an area stands, since a clip's times, spaces and the frames its motion is asked over do not depend on them. A request of another tool anywhere else has no such value, and stops, naming the tool that fills it first.

- `motion` of the clip's `timeline --json` entry ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#a-clips-times-and-spaces)): `clip`, the place of the clip whose video or image sequence is the motion's media, and `first` and `last`, the first and the last frame of that media the clip shows. A clip whose `motion` is `null` stops, since there is no video or image sequence for its motion to lie on.
- `media` and `fps` of the entry at `motion.clip`: the file or image sequence directory given to `tracking/track` and `probe`, with `fps` as `--fps` for an image sequence.
- `probe --frames --json` of that media ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md)): the media time of each of its frames, in order, read once for each media. A time `tracking/track` prints names the frame whose presentation interval holds it ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#motion-data)), so these times tell which frames a run holds, whether two frames are neighbours, and whether two written frames are one frame.
- `space` and `ownSpace` of the clip's entry: whether the key a request names lies in the media pixels of the motion's media.
- `instant` of the clip's entry, and the `mediaTime` of the entry at `motion.clip` in `timeline --at <instant> --json`: the frame the clip's instant shows, `speed`, `in`, `loop`, `timeRemap` and a parent's time map applied by frames.
- `box` and `masks` of the entries in `timeline --at <instant> --json`: where a clip target's box and the clip's masks lie in output pixels, and `box` of the entry at `motion.clip`, whose `rect` and `quad` give the map from output pixels back into the media pixels of the motion's media ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#a-clips-times-and-spaces)).
- For a request inside a compound clip written as a sequence object (`{"kind": "sequence", ...}`), every fact above comes from `timeline --nested <place> --json` and `timeline --nested <place> --at <instant> --json`, the report of the nested sequence at the compound clip's place on its own clock, so its instant may lie at a time the outer sequence never shows it. Its clip target names a clip of that nested sequence.
- `clock` of the clip's entry, `{clip, origin, speed}`, the map frames reports from the times the clip writes to sequence time: a keyframed target's first keyframe, and a request's keyframe, lies at sequence time `origin + at / speed`, and the `mediaTime` of the entry at `motion.clip` in `timeline --at` at that time is the frame it shows. The tool applies the map as reported and derives no rule of its own.

The target is tracked with `tracking/track` from the reference frame to `first`, and from it to `last`, as `--to`, and the samples of both are joined in time order, so it is tracked over every frame the clip can show and no further. The `colorSpace` of the clip at `motion.clip`, as the document writes it, is given as `--color-space`, and `--print report` is given so it prints each frame's confidence and the frames tracked below the least beside the motion data, and `--min-confidence` and `--below-confidence` of the run where they are given. A `tracking/track` that stops (a target lost on its own frame, a time past the media) stops the tool with the command line it ran and what it printed.

## Where a target is lost

A tracker walks out from the frame a target is written on in each direction and stops at the first frame it loses the target on ([tracking/track](../track/README.md)), so the frames tracked may be fewer than the frames asked. The tool compares the two for every request, frame by frame, on the frames `probe --frames` gives: the frames asked are those from `first` to `last` of the clip's `motion` entry, a frame asked is lost where no sample names it, and a run is a run of frames tracked with no frame of the media between them. So two runs of `tracking/track` that end on neighbouring frames, as the run from each side of a stretch does where each lost the target on the other's edge, are one run and leave no frame lost. Where a frame asked is lost, it prints a line to standard error that names the request's place, the motion's media, the runs tracked and the runs of frames lost, each by the times of its first and its last frame, and a run of one frame by its time, as `at 2.2`:

```
tracking/follow: storyline[0]#shot.connected[3]#total: motion: the target is tracked in /path/to/shot.mp4 from 1.88 to 2.08, and lost from 0 to 1.84 and from 2.12 to 2.96
```

The document is filled and printed all the same, since a lost target is a measurement and not a mistake of the document, and frames rules what a document does with frames no span covers ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#where-no-span-covers)): before the first run, after the last, and with `"gaps": "hide"` between two runs, the clip shows only where a span covers the frame, a clip parented to it keeps its own window and takes from it there the motion of the last frame a span covers before, or of the first after where none is before, so a cover on a line that moved on stands still there, and a storyline clip whose edit range shows such a frame stops at `resolve`. The line is printed whatever `gaps` writes, since a hold or an interpolation is not what the tracker found, and a clip that ends early, a child that stands still or a motion that drifts off its subject is traced to the frames its target was lost on. Where the line shows, look at those frames: track the thing with another tracker (`"tracker": "planar"` on its request for a plane), or, where the thing shows again later, write where it is there as a keyframe of the request ([The requests](#the-requests)), and the gap left is written as `gaps` says. The line then names the frames still lost, as `from 2.12 to 2.16`.

## Frames tracked with a low confidence

Every frame `tracking/track` tracks has a confidence from 0 to 1, how far what the tracker measured on it bears out that the target lies where it reports, and the frames below the least are those where the target may lie off its place, behind a cover that grows, or a row off on a list whose rows are drawn the same ([tracking/track](../track/README.md#the-trackers)). The tool runs `tracking/track` with `--print report`, so it reads those frames beside the motion data, and a frame of the motion written is low where the run it takes its sample from reported it so. Where a frame is, it prints a line to standard error that names the request's place, the motion's media and the runs of those frames, as the line of a lost target names its runs:

```
tracking/follow: storyline[0]#shot.connected[3]#total: motion: the target is tracked in /path/to/list.mp4 with a confidence below the least asked from 1.2 to 1.6, where it may lie off the target
```

The motion is written all the same with `continue`, since the place taken is the one the tracker's evidence bears out most, and a confidence is a measure and not a loss. Where the line shows, look at those frames, and where the clip sits off its subject, write where the target is there as a keyframe of the request ([The requests](#the-requests)). With `--below-confidence stop` the walk ends at the first of those frames instead, so it and the frames past it are lost, and the line of a lost target names them.

## What it does not cover

- A sequence document named as media by its file is a document of its own, which the tool does not write: run the tool on it first.
- A request among a template instance's arguments stops, a sequence argument's clips included, since the clips of a template instance are its template's and where an argument lies is the template's, which `timeline` names by the template's places.

## Example

The box of the worked example, kept on the moving card:

```json
{
  "kind": "sequence",
  "format": { "size": [640, 360], "fps": 25 },
  "storyline": [
    { "id": "shot", "kind": "media", "media": "/path/to/shot.mp4",
      "connected": [
        { "at": [0.4, 2.6], "parent": "shot", "kind": "rect", "area": [150, 194, 132, 92],
          "stroke": { "width": 4, "paint": "#3DDC84" }, "motion": { "tool": "tracking/follow", "target": "area" } } ] }
  ]
}
```

```sh
frames tracking/follow /path/to/box.json > /path/to/out/box.frames.json
frames still /path/to/out/box.frames.json --at 2 -o /path/to/out/check.png
```

The box's `motion` is filled with the motion data of its area tracked through the shot from the frame at 0.4 seconds to the frames the box shows.

## Alternatives considered

An argument that names the frame the target and the clip's values are written on, so tracking starts from a frame other than the one the clip's instant shows: a document could then hold a target area `ocr/find-text` found on one frame and an argument naming another, and the motion would start from a rectangle found on a different frame. The frame is one fact with one source, the frame `timeline` reports for the clip's instant. A motion from another frame is written as motion data, by `tracking/track` or by another tool.

A clip target written as a clip area of [FRAMES-2](../../../../spec/FRAMES-2/SPEC.md#clip-areas), with its `padding` and its rule of one space: a clip area is a value frames reads in the space of the clip that writes it, and a target is carried through the report from wherever the named clip lies into the media pixels of the motion's media, so one form would mean two things. A target larger than a clip is written as an area.

A target that names another clip left to a null parented to the motion's media and carrying the motion, with the clip that should follow parented to it: it works where the named place is written in the media pixels of the motion's media, and not where it is known only as another clip's box in another space, an outline written in output pixels over a conformed picture, or a clip in another parent's media.

The option of the parts named `motion`, as it was named beside the key it fills: the request stands at a clip's `motion`, so its messages would name `motion.motion`, one word for the clip's motion and for a list of its parts. `parts` names what the list holds.

A part of a motion kept by writing each frame's quad as the similarity image of the target with the parts left out: frames takes a motion and fits none to quads, so a scale 1 or a rotation 0 written on each sample keeps a part out, and a quad is written only for the perspective a corner pin takes ([FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#alternatives-considered)).

A quad written wherever the tracker measures one: frames stops on motion data with quads on a clip without a corner pin, since nothing there takes the perspective, so a planar tracker named for a title would stop the document. A quad written only where the clip writes a corner pin goes where it is taken.

Gaps filled by default, held or interpolated: the motion written over a gap is made up where the tracker found nothing, and a clip drawn there sits off its subject with nothing in the document saying so. `hide` writes only what was tracked, and `hold` and `interpolate` are a request's choice, which the report and the line on standard error still trace to the frames lost.

The frames before the first run and after the last held by `hold`: a hold there has no run on its far side, so it would write a motion over frames the target was never found on again up to the edge of the frames asked, and an interpolation has no second end. Where the clip must be drawn there, a keyframe of the request writes the target on one of those frames.

A target lost on a frame asked told by a stop, or by a key of the motion data that names the frames asked: a stop refuses a measurement whose effect on the document [FRAMES-12](../../../../spec/FRAMES-12/SPEC.md#where-no-span-covers) already rules, and the run's other motions are lost with it, while a key would write into the document a second fact beside `spans`, one frames does not read. A key of `tracking/track`'s output that names where the target was lost would tell what its span, the frames asked and the frame times of `probe --frames` already give.

Frames tracked with a low confidence written as lost by default: a confidence is how far the tracker's evidence bears out the place taken, so those frames are mostly right, and a gap there would lose a motion that is right. The line and the report name them so they are looked at, and `--below-confidence stop` loses them for a run that asks it.

## Check

The check runs without frames and without the tracker, on frames and tracker output recorded in `source/tracking/Tests/tools/follow/fixtures/`, and reads `tool_support.py` from `source/tool-support/python/`, so it also runs before `source/tracking/build.sh` has. From the repository root:

```sh
python3 -m unittest discover -s source/tracking/Tests/tools/follow
```
