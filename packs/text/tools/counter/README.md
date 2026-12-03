# text/counter

Fills each `text/counter` request of a document with a compound clip that counts from one number to another: a figure that climbs to a total, a price that drops, a percentage that fills.

frames takes no text that changes inside one title: a title's text is shaped once, and a name that changes at an instant is two clips cut there ([FRAMES-4](../../../../spec/FRAMES-4/SPEC.md)). So a count is a title for each number, one after another, and this tool writes them: a request stands where media does, and is replaced by a sequence object, a compound clip ([FRAMES-3](../../../../spec/FRAMES-3/SPEC.md)), that holds the titles. The clip that carries it is one clip, with its own `position`, `scale`, `opacity`, animation and `parent`.

## Running it

```
frames text/counter <document.json | ->
```

It is one Python 3 script that uses the standard library alone, in the tool's directory of the pack `text`, `packs/text/tools/counter/` in the frames repository. `frames install` with the pack's directory installs it. It prints the filled document on standard output, so it chains into the next tool or into `render`:

```
frames text/counter /path/to/edit.json | frames render - -o /path/to/out/edit.mp4
```

The document is an absolute path, or `-` for standard input. The tool runs no frames command and reads no media. What it cannot fill stops with `text/counter: <place>: <reason>` on standard error and exit code 1, and nothing is printed. The tool checks the request and leaves the title's own keys to frames, which checks the filled document: a message from frames at `<place>.clips[k]`, the place of a request followed by `clips[k]`, is about the title of its k-th number, which the tool writes from the request's `title`, so the fix goes in `title`.

## The request

```json
{ "kind": "media", "at": [1, 5],
  "media": { "tool": "text/counter", "to": 12840, "duration": 3, "hold": 1, "ease": "ease-out", "separator": ",",
             "title": { "text": [ { "text": "{value}", "style": "figure" }, { "text": " users", "style": "unit" } ],
                        "style": "title", "placement": "center" } } }
```

| Key | Meaning |
| --- | --- |
| `to` | the number the count ends on. Required |
| `from` | the number it starts on. Default 0. A count runs down where `from` is above `to` |
| `duration` | the seconds the count takes, above 0. Required |
| `hold` | the seconds the last number stays after the count. Default 0 |
| `ease` | how the number moves from `from` to `to`: `linear` (the default), `ease-in`, `ease-out`, `ease-in-out`, `back-out`, `bounce-out`, `step`, or a cubic Bézier `[x1, y1, x2, y2]`, each as a keyframe's span takes it ([FRAMES-4](../../../../spec/FRAMES-4/SPEC.md)). A spring stops |
| `decimals` | the digits written after the decimal point, a whole number from 0. Default 0 |
| `separator` | the string written between groups of three digits of the whole part, such as `","`. Default none |
| `title` | a title clip's keys without `kind` and `at`, which the tool writes. Each `{value}` in its `text`, a string or the `text` of its runs, is the number. Required, with at least one `{value}` and a `style`, as every title takes |
| `size` | the compound clip's frame, `[width, height]`. Default: the `format.size` of the sequence the request is in |
| `fps` | the frames a second the number changes at. Default: the `format.fps` of the sequence the request is in |

- **The number.** The count has N = `duration` × `fps` frames, rounded to a whole number and at least 1. Frame k shows `from` + (`to` − `from`) × f(k / (N − 1)), f the ease, so the first frame shows `from` and the last frame of the count shows `to`. It is rounded half away from zero to `decimals` digits, and a number that rounds to zero carries no sign.
- **One title for each number.** Frames in a row that show the same text are one title, from the first of them to the next change, so a count from 0 to 10 over three seconds is eleven titles, and the last one lasts through `hold`.
- **A unit beside the number** goes in the same text: a run after `{value}` with its own style follows the number as it grows, as any text does. Give the figure's style tabular figures (`"features": { "tnum": 1 }`) so the digits do not shift as they change.
- **The compound clip.** It lasts `duration` + `hold` seconds, its frame is `size` with a transparent background, and the title is placed in that frame as it would be in the sequence. Its styles are the document's, since a compound clip written in a document takes that document's theme. The clip that carries the request takes every key a media clip does.
- **A request stands where media does**: a media clip's or a storyline clip's `media`, at any depth of compound clips written as sequence objects. One anywhere else is filled the same way, and frames stops on the document if the place takes no media.

## What it does not cover

- A shape that follows the width of the number as it changes (an underline, a box fitted to the figure): the compound clip's box is its frame, not the text's. Write the count's `size` as the box to follow, or put the mark in the title as its `background`.
- A count whose frames follow a clip's `speed` or `timeRemap`: the titles are cut at `fps` on the compound clip's own time, so a slowed clip holds each number longer.
- A request among a template instance's arguments is filled with the format of the sequence that holds the instance.

## Check

```
python3 -m unittest discover -s source/text/Tests/tools/counter
```
