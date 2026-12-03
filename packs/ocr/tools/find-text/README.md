# ocr/find-text

`ocr/find-text` is a tool of the pack `ocr` ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#tools)): it takes a document whose areas may hold a request for it, a place named by its text on screen, and gives the same document with each of those requests filled with the rectangle [`ocr/recognize`](../recognize/README.md) finds, so once every request in it is filled the result is a plain frames document that any frames command takes.

```sh
frames ocr/find-text /path/to/edit.json | frames render - -o /path/to/out/edit.mp4
```

frames takes areas as rectangles `[x, y, w, h]` and clip areas `{"clip": "<id>", "padding": p}` ([FRAMES-2](../../../../spec/FRAMES-2/SPEC.md)), and `ocr/recognize --json` reports every line it recognises in a picture with its rectangle. This tool joins the two: it reads only frames' machine output (`timeline --json`, `timeline --at <t> --json`, `timeline --nested <place>`) and what `ocr/recognize --json` prints, never a resolved document, and links no frames code.

## Running it

It is a Python 3 script that uses the standard library alone, in the tool's directory of the pack `ocr`, `packs/ocr/tools/find-text/` in the frames repository, with the module `tool_support.py` it imports beside it: the code the Python tools of the repository's packs share, which `source/ocr/build.sh` copies there from `source/tool-support/python/` when it builds `ocr/recognize`. It is installed with its pack, with `frames install` once `ocr/recognize` is built ([its README](../recognize/README.md#running-it), [FRAMES-17](../../../../spec/FRAMES-17/SPEC.md#packs)), so the recognizer it runs is in the same pack wherever it is. `frames ocr/find-text` runs it with `FRAMES_EXECUTABLE` set to the frames that runs it, which it runs for every frames command it needs, `ocr/recognize` among them, so the tool, the recognizer and the commands they run are one frames. Its version is the `version` of its pack, and the pack's `engine` is the frames it is written for, which frames checks before it runs the tool. Run by anything but frames, a document that holds a request for it stops, since `FRAMES_EXECUTABLE` is not set.

```
frames [global options] ocr/find-text <document.json | -> [--languages <tag>[,<tag>...]] [--report <report.json>]
```

- The global options written before `ocr/find-text` are frames' own (`--theme`, `--decoder`, `--renderer`, `--mixer`, `--encoder`, `--shaper`, `--memory`), which frames gives the tool before its arguments ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#tools)). The tool passes them unchanged to every frames command it runs, and `ocr/recognize` passes them on to the frames commands it runs in turn, so every command of a run reads the document and its media with one theme, one decoder and one budget of memory.
- `<document.json>` is an absolute path, or `-` for standard input. The document is printed to standard output, and a stop prints `ocr/find-text: <reason>` to standard error and exits with 1. An empty standard input, as a tool before it in a pipe that failed leaves it, stops with `ocr/find-text: standard input is empty, so there is no document to read`. A message names a text as a JSON string, its letters outside ASCII as written: `"합계" (no nth) matches no recognised line in /path/to/board.png`.
- A command it runs that fails stops the tool with the command line it ran, the global options it passed included, and what that command printed, so a theme left out shows: `ocr/find-text: /path/to/frames timeline /tmp/find-text-1a2b/document.json --json failed: frames: ...`.
- `--languages` gives `ocr/recognize --languages` the recognition languages, BCP 47 tags in order of preference. Without it Vision detects the language of each picture. Give it for lines that mix scripts, with the non-Latin language first (`ko-KR,en-US`).
- `--report` writes what was filled to a `.json` file, so a rectangle of the filled document can be traced back to its text. The path is absolute and ends in `.json`, compared ignoring case, and another path, or the document's own, stops before the document is read. The report is written before the document is printed, and a stop writes none.

The report is `{"ocr/find-text": "<version>", requests}`: its first key is the tool's name set to its version, the `version` of its pack, as frames' machine output names its command ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#machine-output)), and `requests` holds each request filled, in the order of the document, as `{place, key, request, media, mediaTime, page, lines, rect}`:

```json
{
  "ocr/find-text": "0.1.0",
  "requests": [
    { "place": "storyline[0]#menu.connected[0]#box", "key": "area",
      "request": { "tool": "ocr/find-text", "text": "Cinnamon bun", "padding": 8 },
      "media": "/path/to/board.png", "mediaTime": null, "page": null,
      "lines": [ { "text": "Cinnamon bun 3.80", "rect": [212, 418, 236.5, 31] } ],
      "rect": [204, 410, 252.5, 47] }
  ]
}
```

`place` and `key` are the clip and the key the request stands at, as the tool's messages name them, and `request` is the request as written. `media`, `mediaTime` and `page` are the picture read: the media file or image sequence directory, the media time of the frame, `null` for a still or a page, and the page, `null` for any medium but a PDF. `lines` are the recognised lines the request matched, in `ocr/recognize`'s order, each `{text, rect}` as `ocr/recognize --json` gives it: one for `text`, and for `from` and `to` both ends and every line between them. `rect` is the rectangle written, padding and aspect ratio included.

## The requests

A request is a hole a tool fills ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#requests)): an object with the key `tool`, which names the tool, and that tool's arguments beside it. This tool fills the requests whose `tool` is `ocr/find-text`:

| Request | Means |
| --- | --- |
| `{"tool": "ocr/find-text", "text": "Total", "nth": 0, "padding": 8}` | the recognised line that contains the text |
| `{"tool": "ocr/find-text", "from": "Sourdough", "to": "Flat white", "fromNth": 0, "toNth": 0, "padding": 8}` | the rectangle around the `from` line, the `to` line and every recognised line whose vertical centre lies between the top of the higher one and the bottom of the lower one |

Either takes `"aspectRatio": [w, h]`, below.

- A request stands wherever an area does, as a `crop`, an `area` and a mask's `area`, on a clip and in a keyframe, and as the `area` of a point `{"area": <request>, "point": "right"}`, which stands as a `position`, a mask's `position`, a point of a `cornerPin`, and in a path's or a path mask's `points` as a vertex's point, `{"vertex": {"area": <request>, "point": "right"}}`, in the places below. Anywhere else it stops.
- `text`, `from` and `to` are text that is not only whitespace. Text is compared with whitespace removed, and a line matches when it contains the text. Case counts.
- `nth`, `fromNth` and `toNth` pick one match, whole numbers counted from 0 in the order `ocr/recognize` lists lines: top to bottom by row and left to right within a row.
- Without `nth`, text that more than one line contains stops, and the message lists every match with its rectangle and line. The same holds for each end of a `from`/`to` request.
- Text that no line contains, or an `nth` past the last match, stops, naming the place, the text, the nth and the media read.
- `padding` grows the rectangle found on every side, in the pixels of the media searched. It is optional, 0 or more, and 0 by default.
- `aspectRatio` `[w, h]`, two numbers above 0, makes the rectangle written that ratio and keeps it inside the picture searched. The part of the padded rectangle inside the picture grows about its centre along one axis until its width to its height is w to h, then slides to lie inside the picture, whose size is the `size` `ocr/recognize --json` reports for it. So a `crop` that zooms on the text, given the ratio of the clip's box (the frame's `size` for a storyline clip), fills the box with no transparent band past the picture, which a `fit` conform of a rectangle of another ratio leaves ([FRAMES-9](../../../../spec/FRAMES-9/SPEC.md)). Where the picture holds no rectangle of that ratio around that part, it stops, naming the picture, its size and the ratio. It is optional, and without it the rectangle is the padded one. The ratio is two numbers, as `format`'s `size` is, so a frame's size is written as it stands and 16 by 9 is exact, which a number such as 1.7778 is not.
- A request holds the keys of one of the two, and any other key stops.
- A request for any other tool is left as written, so this tool and another chain in either order where neither needs a value the other finds. A target for [`tracking/follow`](../../../tracking/tools/follow/README.md) named by its text is the clip's own `area` holding an `ocr/find-text` request, which the motion request names with `"target": "area"`, so this tool runs first: `frames ocr/find-text /path/to/edit.json | frames tracking/follow - | frames render - -o /path/to/out/edit.mp4`.

## Where it works

A request is searched in the pixels its key is written in, which `timeline --json` reports for every clip ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#a-clips-times-and-spaces)): a `crop` or a `mask` in the clip's `ownSpace`, and a `position`, `area`, `points` or `cornerPin` in its `space`. Where that space is the media pixels of a clip whose media is a video, an image, an image sequence or a page of a PDF, the request is searched in that clip's media. So a child of a storyline clip or a media clip is searched in its parent's media, and so is a child of a shape placed by `area` or `points`, of an adjustment clip or of a clip with a corner pin that is itself written in such media, as frames places it.

Anywhere else it stops, naming the place and the space its entry reports:

- output pixels: an unparented clip, a storyline clip's `position` and `cornerPin`, and a child of a solid or of a storyline clip with a corner pin;
- a box: a child of a title or of a rect or ellipse placed by `width` and `height`, and such a rect's or ellipse's own `mask`;
- a title's text box: a title's own `mask`;
- the media pixels of a compound clip or a template instance, whose picture is drawn and not read;
- an audio clip, which has no picture.

A request inside a compound clip the document writes as a sequence object (`{"kind": "sequence", ...}`), at any depth, is searched as one outside it, in the report of the nested sequence at the compound clip's place on its own clock: `timeline --nested <place> --json` and `timeline --nested <place> --at <t> --json` ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#a-clips-times-and-spaces)), where `<place>` is the compound clip's place as `timeline` prints it (`storyline[0]#frame`, deeper `storyline[0]#frame.media.storyline[1]#inner`). So its spaces are the nested sequence's, with its theme merged over the outer one, and its frame is the one its instant or keyframe shows on the nested clock, which may be a time the outer sequence never shows it at. Its messages and its report name it by that place, `storyline[0]#frame.media.storyline[0]#shot.connected[0]: area`.

Under a rect or ellipse placed by `width` and `height`, an `area` or the area of a point is in the box its parent gives its children, which is that parent's clip area ([FRAMES-2](../../../../spec/FRAMES-2/SPEC.md#clip-areas)), so the stop says how to write it: `{"clip": "<the parent's id>"}` for an area and `{"area": {"clip": "<the parent's id>"}, "point": "bottom-right"}` for a point, with the parent's id and the point as written. A crop or a mask in a clip's own box, where a clip area stops, and a place in a title's box, whose text `evaluate` reports, get no such form.

## The frame searched

A still or a page has one picture. On a video or an image sequence the request is searched on the frame the searched clip shows at the sequence time its value takes effect at, read from the entry of the clip that writes it:

| Request | Sequence time |
| --- | --- |
| a static value | the clip's `instant` |
| a keyframe's value | its `at` carried by the clip's `clock`, `origin + at / speed` |

The tool writes a copy of the document with a value in the place of every request, its own and every other tool's, since frames takes none: a placeholder rectangle where an area stands, and no `motion` where a motion request stands, since a clip's times and spaces do not depend on its motion. So frames resolves it and times its clips as it times the document once its requests are filled. A request of another tool anywhere else has no such value, and stops, naming the tool that fills it first. It reads `timeline --json` once, and `timeline --at <t> --json` once for each sequence time, for the document's sequence and for each compound clip that holds a request (with `--nested <place>`), whose entry for the searched clip gives the `mediaTime` of the frame its time map shows there, whether the clip draws anything at t or not and inside the sequence or outside it. So `speed`, `in`, `loop`, `timeRemap` and transitions are applied by frames, and the tool computes no time and follows no parent.

The media are read with `ocr/recognize --json` at that media time, as `--at`: the searched clip's `media`, its `page` as `--page`, an image sequence's directory with the `fps` its entry reports as `--fps`, the searched clip's `colorSpace` as `--color-space`, and `--languages` as given. So a rectangle found lies where that clip shows the line. Each distinct media file, time, page, rate, colour space and languages is read once.

## What it does not cover

- Text drawn by frames (titles), which `evaluate` reports exactly in `texts` and `characters`.
- A sequence document named as media by its file is a document of its own, which the tool does not read or write: run the tool on it first. A request left in it stops the frames command that reads it.
- A request among a template instance's arguments stops, a sequence argument's clips included, since the clips of a template instance are its template's and where an argument lies is the template's: `storyline[0]#card: media.args.screen.storyline[0].crop: an ocr/find-text request stands among the arguments of a template instance, whose clips are its template's, so it is not filled: write the rectangle`.
- A template with `--args`.

## Example

A board shown as a still, a box drawn around one of its lines, and a note at its right:

```json
{
  "kind": "sequence",
  "format": { "size": [1920, 1080] },
  "storyline": [
    { "id": "menu", "kind": "media", "media": "/path/to/board.png", "duration": 4,
      "connected": [
        { "id": "box", "parent": "menu", "kind": "rect", "area": { "tool": "ocr/find-text", "text": "Cinnamon bun", "padding": 8 },
          "stroke": { "width": 6, "paint": "#F2B33D" } },
        { "parent": "menu", "kind": "title", "text": "New this week", "style": "subtitle", "anchor": "left",
          "position": { "area": { "tool": "ocr/find-text", "text": "Cinnamon bun", "padding": 28 }, "point": "right" } } ] }
  ]
}
```

```sh
frames ocr/find-text /path/to/menu.json > /path/to/out/menu.frames.json
frames still /path/to/out/menu.frames.json --at 1 -o /path/to/out/check.png
```

The box's `area` and the note's point are filled with `[x, y, w, h]` in the board's pixels, as `frames ocr/recognize /path/to/board.png` reports the line, grown by the padding.

## Check

The check runs without frames and without the recognizer, on frames and recognizer output recorded in `source/ocr/Tests/tools/find-text/fixtures/`, and reads `tool_support.py` from `source/tool-support/python/`, so it also runs before `source/ocr/build.sh` has. From the repository root:

```sh
python3 -m unittest discover -s source/ocr/Tests/tools/find-text
```
