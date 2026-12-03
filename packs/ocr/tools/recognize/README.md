# ocr/recognize

`ocr/recognize` is a tool of the pack `ocr` ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#tools)): it reads the lines of text Vision recognises in a picture of a medium, an image, a page of a PDF, or frames of a video or an image sequence, and prints each line with its rectangle in the medium's pixels, so a place found by its text is written in a document as the rect area it gives ([FRAMES-2](../../../../spec/FRAMES-2/SPEC.md)).

```sh
frames ocr/recognize /path/to/board.png
```

```
size 1920x1080
[212, 418, 237, 31]  Cinnamon bun 3.80
[212, 470, 198, 31]  Flat white 3.20
```

frames takes a place as a rectangle `[x, y, w, h]` in media pixels, and gives the pictures of a medium with `extract`. This tool joins the two: it reads only frames' machine output (`probe --json`, `extract --json`) and the pictures `extract` writes, decodes no medium itself, and links no frames code, so a rectangle it prints lies where frames draws that line. A request for [`ocr/find-text`](../find-text/README.md) names a place by its text, and that tool runs this one to fill it.

## Running it

It is a Swift program on Vision, built from the package `source/ocr` in the frames repository by `source/ocr/build.sh`, which builds it for release and copies the executable `recognize` into the tool's directory, `packs/ocr/tools/recognize/`, where its `tool.json` names it. It is installed with its pack, with `frames install` once it is built ([FRAMES-17](../../../../spec/FRAMES-17/SPEC.md#packs)):

```sh
source/ocr/build.sh
frames install "$PWD/packs/ocr"
```

`frames ocr/recognize` runs it with `FRAMES_EXECUTABLE` set to the frames that runs it, which it runs for `probe` and `extract`, so the tool and the commands it runs are one frames. The pack's `engine` is the frames it is written for, which frames checks before it runs the tool. Run by anything but frames, it stops, since `FRAMES_EXECUTABLE` is not set. It needs macOS 14 or later.

```
frames [global options] ocr/recognize <image | pdf | video | image sequence> [--fps <rate>] [--page <n>] [--at <t> | --from <t> --to <t> --step <s>] [--languages <tag>[,<tag>...]] [--color-space <name>] [--json]
```

- The global options written before `ocr/recognize` are frames' own (`--theme`, `--decoder`, `--renderer`, `--mixer`, `--encoder`, `--shaper`, `--memory`), which frames gives the tool before its arguments ([FRAMES-25](../../../../spec/FRAMES-25/SPEC.md#tools)). The tool passes them unchanged to `probe` and `extract`, so the medium is read with the decoder and the budget of memory the run names.
- The medium is an absolute path: an image or a PDF, read whole, or a video or an image sequence's directory, read at `--at` or over a range. A directory is an image sequence, and any other path is the medium `probe` finds it to be. Sound has no picture and stops.
- `--fps <rate>` is the rate an image sequence is read at, the `fps` its media form writes, a number above 0. An image sequence needs it, since its files give no rate, and `--fps` with a file stops, since a file gives its own.
- `--page <n>` names the page of a PDF, a whole number from 1. Without it a PDF of one page is that page, and a PDF of more than one page stops, naming its page count. A `--page` with an image sequence, above the page count, or with a file that is not a PDF stops.
- `--at <t>` reads a video or an image sequence at that media time, and a range, `--from <t>`, `--to <t>` and `--step <s>`, reads it at every time from + k × step, measured to the microsecond, before `--to`. Without either it is read at time 0. `--at` and `--from` lie in `[0, duration)`, `--to` at most at the duration and after `--from`, and `--step` is at least a microsecond. `--from` defaults to 0 and `--to` to the duration. A range is any of `--from`, `--to` and `--step`, and it needs `--step`, and `--at` with any of them stops. A still, an image or a page, takes neither `--at` nor a range. The picture read at a time is the frame shown at it, as `extract` picks it.
- `--languages <tag>[,<tag>...]` gives the recognition languages, well-formed BCP 47 tags in order of preference, separated by commas, as `en-US,ko-KR`, which are matched against the languages Vision recognises, ignoring case. Without it Vision detects the language of each picture, which reads text in one language, accents and Chinese and Japanese included. Give it for lines that mix scripts, such as Korean with English words and numbers, with the non-Latin language first: Vision reads only what the listed languages cover, led by the first, so `ko-KR,en-US` reads `Total 12,000원` and `en-US,ko-KR` misses the Korean. A list that is not well-formed tags stops, and so does a tag Vision has no model for, before any picture is read, naming it and listing the languages Vision recognises.
- `--color-space <name>` reads the medium in that colour space, over what the file says, as a media clip's `colorSpace` corrects it, and is passed to `extract --color-space`, which checks the name ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md)). Without it the file's tags apply. So a rectangle found lies where a clip with that `colorSpace` shows the line.
- `--json` prints the machine output in place of the text ([Output](#output)).
- A stop prints `ocr/recognize: <reason>` to standard error and exits with 1. Where a frames command fails, the reason is the command and what frames printed, as `ocr/recognize: frames extract: <what frames printed>`.
- The pictures are read from the picture stream of one `extract -` through a pipe, each recognised as it is read, so none is written to disk and one is held at a time over a range however long. Where a frames command fails, its standard error is read whole, however long.

## Output

The text, for people, is `size WxH` on the first line, the picture's size in media pixels, then one line for each line recognised, `[x, y, w, h]  text`, its rectangle rounded to whole pixels. Where more than one frame is read, as over a range, the lines of each frame stand under a line `time <t>`, the media time it was read at. Programs read `--json`.

With `--json` it prints one JSON object, `{size, languages, frames}`:

```json
{
  "size": [1920, 1080],
  "languages": null,
  "frames": [
    {
      "time": 0,
      "lines": [
        {
          "text": "Cinnamon bun 3.80",
          "rect": [212, 418, 236.5, 31]
        },
        {
          "text": "Flat white 3.20",
          "rect": [212, 470, 198.25, 31]
        }
      ]
    }
  ]
}
```

- `size` is `[width, height]` of the picture in media pixels, for a page its size in points.
- `languages` is the list of tags as `--languages` gave them, or `null` where Vision detected the language.
- `frames` holds each frame read, in time order, as `{time, lines}`: `time` the media time asked, and `lines` its recognised lines in reading order. An image and a page have one frame at time 0.
- Each line is `{text, rect}`: the text Vision recognised, and its rectangle `[x, y, w, h]` in media pixels, for a page in points, x and y from the picture's top left.
- Numbers are rounded to the millionth and written as the shortest decimal that reads back to them, with no exponent, as frames writes machine output ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#machine-output)).

Lines come top to bottom by row and left to right within a row. Lines whose vertical centres lie within half the shorter one's height of each other are one row, and a row is every line such a chain reaches. This is the order `ocr/find-text`'s `nth` counts matches in.

## How it reads a picture

- **The picture is the one frames draws.** The tool learns the medium from `probe` (`probe --frames --fps <rate>` for an image sequence), checks the times asked against it, and reads the pictures of `extract <medium> -`, its picture stream ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#the-picture-stream)), each an analysis picture ([FRAMES-26](../../../../spec/FRAMES-26/SPEC.md#analysis-pictures)): a PAM image in sRGB at 8 bits per channel with straight alpha, read as Image I/O reads the PNG of the frame, HDR tone mapped and wide gamut clipped, on the medium's media pixel grid, a video's clean aperture made square ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md)). The stream is read to its end, and a count of pictures other than the times asked stops, naming both.
- **A raster is read over black.** The picture's colour alone is read, its alpha dropped, so a transparent part of an image reads as black, and dark text on it is not found.
- **A page is read finely and reported in points.** `extract` draws a page whole, over white, at the scale its picture carries on its `# scale` line, 4 pixels per point or the largest at which its decoder holds the whole page where that is less ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md#the-picture-stream)), and the tool divides every rectangle it finds there by that scale, so its results are in the page's points at either scale and the scale never shows in them. At one pixel per point an 8 point footnote is about 8 pixels tall, below what Vision reads, and at 4 it is about 32. The page over white is read, so the text of a page that paints no background is found.
- **Recognition is fixed.** Every picture is read with Vision's accurate text recognition, revision 3, with language correction, no custom words and no minimum text height, in the languages given or the language Vision detects, so the same picture gives the same lines. What makes one line is Vision's: another recognizer can split or join lines differently.
- **A line's rectangle hugs its ink.** Vision's line box reaches below the text by up to a third of its height, so each is cut, its width kept, to the rows of the picture inside it that hold ink, from its highest to its lowest. The background is the median colour of the rectangle's edge pixels, a pixel's distance from it is the largest difference of one of its red, green and blue components, and a row holds ink where a pixel in it is farther from the background than half the farthest pixel in the rectangle. So the cut holds for dark text on light and light text on dark alike, and text that differs from its background only in hue is ink too. A rectangle in which no pixel differs from its background is kept as Vision gives it.
- **A failure names the frame.** Where Vision fails on a picture, or the picture `extract` wrote cannot be read, the tool stops, naming the option that chose the frame (`--at`, or `--from` for a range, none for a still or time 0), the medium and the media time, then the message: `ocr/recognize: --at: Vision failed on "/path/to/shot.mp4" at media second 1.2: <message>`.

## What it does not cover

- Text drawn by frames (titles), which `evaluate` reports exactly in `texts` and `characters` ([FRAMES-23](../../../../spec/FRAMES-23/SPEC.md)).
- A document: the tool reads a medium, and a place in a document named by its text is a request for [`ocr/find-text`](../find-text/README.md), which finds the clip's media and the frame it shows.

## Check

The check runs without frames, with Vision, on pictures made in code and on a shell script that stands in for frames' `probe` and `extract`, from the repository root:

```sh
swift test --package-path source/ocr
```
