# Recommended structure

This is not part of the specification. It is the structure of the implementation in `source/frames`, which makes the specification easier to keep, and another implementation may ignore it.

## Layers

```mermaid
flowchart TB
    subgraph packs["Packs: the one unit what is added from outside is installed in"]
        subgraph toolLayer["Tools"]
            tools["programs that read media and reports and write values, run when a command names them"]
        end
        subgraph vocabularyLayer["Vocabulary"]
            vocabulary["presets, themes, templates, LUTs, fonts and media"]
        end
    end
    media["media"]
    document["document"]
    subgraph engineLayer["Engine"]
        resolve["resolve"]
        evaluation["evaluation and the roles"]
    end
    results["results: video, stills, sound"]
    reports["reports: probe, timeline, evaluate, locate"]

    media -->|"before resolve: read"| tools
    reports -->|"before resolve: read"| tools
    tools -->|"before resolve: write values"| document
    document -->|"names"| vocabulary
    vocabulary -->|"at resolve: replaced by values"| resolve
    document -->|"when a result is made"| resolve
    media -->|"when a result is made"| resolve
    resolve -->|"resolved document"| evaluation
    evaluation --> results
    resolve --> reports
    evaluation --> reports
```

The layers are those of [FRAMES-25](../spec/FRAMES-25/SPEC.md#layers). The engine is the target `Frames` with the backends of its roles and of the shaping provider: resolve is stages 1 to 4 below, and evaluation and the roles are stages 5 and 6. Vocabulary and tools come in packs, the one unit what is added from outside is installed in: packs found by the `Pack` folder, which reads their data and finds their tools, and the pack `frames` in `FramesCommand`, which holds the presets. Tools sit outside the engine. `ToolLauncher` in `FramesCommand` runs a pack's tool when a command names it, and no stage below runs anything from a pack. A tracker and a recognizer are tools of the packs `tracking` and `ocr`, built from the Swift packages `source/tracking` and `source/ocr`, which link no code of frames and read media through `probe --frames` and `extract`, and what they find comes into a document as motion data and rect areas. `timeline`, `evaluate` and `locate` report what stages 3 to 5 compute, and `probe` the media facts stage 2 reads.

## Stages

```
1. check      walk the JSON tree against the key tables; a template's params are checked where they are written
2. read       the theme (base, --theme, the document's), presets and packs, a template and its arguments,
              media facts (probe), then the media rows of the key tables
3. plan time  storyline clips end to end, transitions, edit and drawn ranges, clip time maps and timeRemap,
              the window of every other clip, lanes
4. plan       nested documents and template instances, the format and content fit, areas and points, crops
              conformed, clip motion checked and timed on its media, parents and track mattes, titles set (shaping provider),
              where each clip is placed and how it is drawn, theme lengths scaled, the sound.
              timeline reports here, resolve writes the resolved document with every file pinned by hash
5. evaluate   the display list at a time, the mix plan
6. roles      decoder (media to working values), renderer, mixer, encoder (working values to the sequence's
              colour space)
```

A command that takes a resolved document reads it and starts at stage 5. `render` checks every role before the first frame: the output paths and the time, every pinned file's hash, the decoder on every pinned media, the renderer on every frame's display list, the mixer on the mix plan and the encoder on each target.

## Drawing a frame

```
evaluate(resolved, t):
  list = display list of the frame size, with the format background
  list += clips on negative lanes visible at t, lowest lane first, in document order
  for each storyline clip whose drawn range holds t (outgoing, then incoming, or the reverse for "over": "outgoing"):
      media time = the clip's time map at its clip time, timeRemap applied, clamped to the media
      inner = picture(frame at that media time, rect = conformed crop at t, dest = its box,
                      filter, radius, border, shadow, transform, opacity, mask, track matte)
              or, for a solid, a path filling the frame
      list += picture(source = [inner], dest = the frame, blend,
                      transition motion, opacity, reveal and matte for its side at t)
  list += the transition cover at t, a colour or a picture
  list += clips on positive lanes visible at t, lowest lane first, in document order:
      values = keyframes at t, with the animation at t, clip motion and the parent's transform composed
      a picture, a path, glyphs or an adjustment, with its mask, track matte, reveal and blend
  return list
```

- A compound clip and a template instance are a picture whose source is the nested display list at their media time.
- A clip used as a track matte draws no item of its own, and is drawn into the track matte of the clip that names it.
- A renderer may draw a glyphs item once and reuse it while only its transform changes. Decoded media frames are cached.

## Colour between the roles

Every picture from the decoder to the encoder is a bitmap of working values ([FRAMES-26](../spec/FRAMES-26/SPEC.md)): RGBA at half float, extended-range sRGB encoded, with premultiplied alpha, so HDR and wide gamut values pass below 0 and above 1.

- The decoder converts each picture from its colour space, the `colorSpace` written where its media is named or else its tags, and tone maps an HDR picture to the target peak its display list item carries (`targetPeak`).
- The renderer composites and filters in the one working space, each formula in its home form and the form-free ones in the form the sequence's `compositing` names, and clips only where a formula says so.
- The encoder converts each frame to the sequence's colour space, clips it to that space's gamut and peak, and tags the file.
- Analysis pictures, which transition mattes read and `still`, `sheet` and `extract` write for looking at and for a program that finds something in a picture, are read at 8 bits per channel in sRGB, each channel from 0 to 1.

The formulas (primaries and their matrices, transfers, H.273 code points, ICC matrix profiles, the BT.2390 EETF) live in one place, the `Color` folder, which the roles, the filters, `transcode` and the previews call, so every backend converts colour alike.

## Modules

The package `Frames` is split into one target for the engine, one per backend of a role or a provider, and one for the commands.

| Target | Owns |
| --- | --- |
| `Frames` | the engine: documents, resolve, evaluation and the role and provider interfaces. It imports no backend |
| `FramesAVFoundation` | the `avfoundation` decoder, mixer and encoder: reading pictures into working values and sound, time stretching, downmixing, writing frames in a colour space with its tags, ProRes, H.264, HEVC Main 10 and AAC |
| `FramesQuartz` | the `quartz` renderer, Core Graphics and Core Image on half float working values: drawing items, filters and LUTs, blend modes, mattes and track mattes as kernels, and the check of a display list before the first frame, and the `metal` renderer, which composites the same lists on the GPU and draws paths and glyphs with the `quartz` drawing |
| `FramesCoreText` | the `coretext` shaping provider |
| `FramesCommand` | the commands, their arguments and messages, the role table that builds each role by name, running a pack's tool (`ToolLauncher`), and the pack `frames` in `Resources/packs/frames` with its presets |
| `FramesTool` | the `frames` executable |

Inside `Frames`, four layers, each a group of modules, one folder per module. `Core` holds what would serve any package, `Module` the mechanisms the engine is built from, which know nothing of the document, `Service` what the engine does, and `Feature` what a command meets. A layer uses the layers before it and none after it.

| Folder | Owns |
| --- | --- |
| `Core/JSON` | reading JSON into a tree, with errors that name a line and column, and writing values back the way they were written |
| `Core/Lock` | a value read and written under a lock |
| `Core/Geometry` | points, sizes and rectangles |
| `Core/Interpolation` | values that interpolate |
| `Core/Random` | a seeded random number generator |
| `Module/Color` | colour spaces, their primaries, transfers and H.273 code points, conversions between working values and a colour space, media colour outside the table (ICC matrix profiles and tone curves), tone mapping and the compositing form: the one place for the colour formulas |
| `Module/Filter` | the filter ops' colour science and reading `.cube` LUTs |
| `Service/Document/Version` | the frames version a document is written by |
| `Service/Document/Place` | where in a document a value is written |
| `Service/Document/Error` | what reading a document stops with |
| `Service/Document/Structure` | the structure of a keyframable value: its objects, its leaves and each leaf's kind, domain and check |
| `Service/Document/Rule` | key rules, value types and the tables of an object's keys |
| `Service/Document/KeyTable` | the key tables, the table of value structures and the vocabulary table |
| `Service/Document/Key` | the key checker |
| `Service/Document/Keyframe` | keyframes, eases, keyframe tracks and reading them |
| `Service/Document/Parameter` | parameters, preset instances and choices |
| `Service/Document/Argument` | filling parameters with arguments |
| `Service/Document/Media` | media kinds and page choices |
| `Service/Document/Clip` | clip kinds, spaces, crops, scales and track matte modes |
| `Service/Document/Shape` | path vertices, strokes, corner radii and trims |
| `Service/Document/Text` | text units and their order, and the names a text style takes: weights, alignments, directions, writing modes and orientations |
| `Service/Document/Color` | colors |
| `Service/Document/Sound` | equalizer band types and crossfade curves |
| `Service/Document/Format` | the shutter |
| `Service/Document/Reference` | the kinds of thing a name refers to, a name's pack and file forms, and the name hints of an unknown one |
| `Service/Time` | time ranges, time maps and played ranges |
| `Service/Sample` | the instant a value is read at, and the instants of a motion blurred frame |
| `Service/Refusal` | what a resolve stops with, and the refusals it names |
| `Service/Theme` | the base theme, merging, checking a theme, and the theme layer of a clip |
| `Service/Preset` | reading presets and evaluating spans |
| `Service/Look` | the look merge of a value's layers, from theme to style to clip, by the value structure of each keyframable key (`Service/Document/Structure`), reading a layer's JSON into that structure, and timing each leaf of the merged value over its keyframes, each number checked against its leaf's domain |
| `Service/Loudness` | the loudness meter over a range of a stereo 48 kHz mix: K-weighting, integrated loudness, loudness range, momentary and short-term maxima, sample peak, and true peak by the peak detector and its interpolating filter, which the `avfoundation` limiter also reads |
| `Service/Media` | what a media file is: its facts and the interface that gives them, its frame times and the frame shown at a time, its color and picture readings, its channel layout, and the interface that hashes a file |
| `Service/Pack` | finding packs and their manifests, presets, themes, media, templates and tools by name, reading a tool's `tool.json`, and instantiating templates |
| `Service/Area` | areas and points, quads, homographies and affine transforms |
| `Service/Text/Bidi` | the bidirectional algorithm: the levels and the visual order of a line |
| `Service/Text/LineBreak` | where a line may and must break |
| `Service/Text/Segmentation` | the words of a text |
| `Service/Text/Font` | font faces, styles and features, and matching a face to what a title asks for |
| `Service/Text/Shaping` | the shaping provider interface and the runs and glyphs it returns |
| `Service/Text/Layout` | text layout: the typesetter (wrapping, boxes, lines, glyph runs) and the units a title animates by |
| `Service/Resolve/Time` | keyframe instants, preset spans and split edits |
| `Service/Resolve/Motion` | motion data |
| `Service/Resolve/Media` | hashing files, pinning media, and checking what a resolved document pins |
| `Service/Resolve/Property` | property values and their keyframes, looks, themes, and presets with their arguments |
| `Service/Resolve/Geometry` | boxes, windows, crops, corner pins, masks and track matte links |
| `Service/Resolve/Title` | title runs, the fonts they name and animation plans |
| `Service/Resolve/Appearance` | media and shape appearance, and filters |
| `Service/Resolve/Sound` | sound plans and audio filters |
| `Service/Resolve/TimePlan` | reading a sequence document, and the time plan: clips, media and their clocks |
| `Service/Resolve/SequencePlan` | the sequence plan: clip geometry, content fit, clip motion, sound, and the resolved document it makes |
| `Service/Resolved/Format` | the resolved format, frame rate and shutter |
| `Service/Resolved/Geometry` | resolved areas, points, quads, placements and path geometry, and conforming a crop |
| `Service/Resolved/Mask` | resolved masks and their samples |
| `Service/Resolved/Text` | resolved text: glyph runs, highlights, underlines and backgrounds |
| `Service/Resolved/Sound` | resolved sounds and crossfades |
| `Service/Resolved/Sequence` | the resolved sequence and its clips, and their track matte links |
| `Service/Resolved/Time` | a media clip's clock, its timing and its playback |
| `Service/Resolved/Motion` | clip motion: its spans and samples, and the similarity of a frame |
| `Service/Resolved/Pinned` | the files and media a resolved document pins |
| `Service/Resolved/Document` | the resolved document as JSON: writing it, reading it and checking it |
| `Service/Evaluate/DisplayList` | the display list: its items, and the list as JSON |
| `Service/Evaluate/Animation` | animation, pass, unit and transition sampling |
| `Service/Evaluate/Clip` | a clip's items at an instant: its space, presentation, shapes, parents and clip area |
| `Service/Evaluate/Frame` | the display list of a frame, and the grain seed of a frame |
| `Service/Evaluate/Mix` | the mix plan, and the plan as JSON |
| `Service/Role` | the decoder, renderer, mixer and encoder interfaces, the bitmaps, sound buffers and targets they exchange, and the stages and times they report |
| `Service/Run` | the memory budget of a run, the recorder of its stages, and the run report and progress |
| `Feature/Render` | the render pipeline from a resolved document through the roles to a PNG, a master with or without a delivery file, or a delivery file alone |
| `Feature/Export` | `still`, `sheet` and `extract`: frames of a video or a sequence drawn to PNG files, or for `extract` written to a stream of PAM images by `PictureStream`, without encoding a video |
| `Feature/Analysis/Command` | what the commands that read media share: the media, page and time an option names, the numbers machine output writes, and their refusals |
| `Feature/Analysis/Flatten` | a display list flattened to the items of a frame: where each lies, what covers it and the media frame it draws |
| `Feature/Analysis/Evaluation` | the report of `evaluate` and its machine output |
| `Feature/Analysis/Location` | the report of `locate` and its machine output |
| `Feature/Analysis/Probe` | the reports of `probe` and their output |
| `Feature/Analysis/Timeline` | the report of `timeline` and its output |
| `Feature/Analysis/Loudness` | the report of `loudness` |
| `Feature/Analysis/Mix` | a sequence's mix through the mixer |
| `Feature/Transcode` | image, audio and video delivery files |

Inside `FramesAVFoundation`, one folder per module.

| Folder | Owns |
| --- | --- |
| `Error` | what the decoder, the mixer and the encoder stop with |
| `Color` | ICC profiles, mastering display values and colour tags |
| `Page` | reading and rasterizing PDF pages |
| `Picture` | converting frames between pixel formats and working values, on the CPU and the GPU |
| `Signal` | resampling and downmixing sound |
| `Convolution` | convolving sound with an impulse response |
| `Decode` | the `avfoundation` decoder and its readers |
| `Encode` | the `avfoundation` encoder and its writers |
| `Mix` | the `avfoundation` mixer and its audio filters |

Inside `FramesQuartz`, one folder per module.

| Folder | Owns |
| --- | --- |
| `Error` | what drawing stops with |
| `Kernel` | the kernels and their library |
| `Color` | the working space |
| `Picture` | rasters, source images and the media picture cache |
| `Filter` | the filter chain and LUTs |
| `Draw` | drawing the items of a display list |
| `Check` | the check of a display list before the first frame |
| `Metal` | the `metal` renderer, its layer compositor and drawn layer cache |
| `Renderer` | the `quartz` renderer |

Inside `FramesCommand`, one folder per module.

| Folder | Owns |
| --- | --- |
| `Error` | what a command stops with |
| `Environment` | the process environment, machine facts and file sizes |
| `Argument` | option and positional rules, and scanning arguments |
| `Role` | the role table that builds each role by name |
| `Context` | what a command runs with, and loading its document |
| `Parse` | parsing a command line |
| `Command` | the commands, their options and outputs, and the command table |
| `Help` | help and usage |
| `Shell` | running a command line, and running a pack's tool |

`FramesCoreText` holds one module, `Shaper`.

Each module holds its types at its top and their values in `Model/`. `python3 Scripts/check-structure.py`, run in `source/frames`, lists a folder that holds both files and modules, a layer that names a type of a later one, and sibling modules that name each other's types in a cycle. Tests follow the targets: `FramesTests` for the engine, one test target per backend, `FramesCommandTests`, `FramesRenderTests` for whole renders, and `FramesTestMedia`, which writes the media the tests use.

## Package

```
frames/
  manifest.toml
  README.md                what frames is, how to build it, the commands and the document reference
  spec/                    the specification
  document/
    ARCHITECTURE.md        this document
    GUIDE.md               the editing loop, and how to write a guide, a how-to or a tool
    PRESET.md              how to write a preset
    PACK.md                how to make a pack, a form, a template and a tool
    MEASUREMENTS.md        the measurements behind the specification's bounds and constants
    howto/<name>.md
  packs/<name>/            packs kept beside frames and installed from here, not part of it
  source/frames/           the Swift package
    Package.swift
    Sources/Frames/                the engine
    Sources/FramesAVFoundation/    Sources/FramesQuartz/    Sources/FramesCoreText/
    Sources/FramesCommand/         the commands
      Resources/packs/frames/      the pack that ships with frames, its presets named frames/<name>
        pack.json
        presets/transition/*.json
        presets/animation/*.json
        presets/filter/*.json
        presets/head/*.json
    Sources/FramesTool/            the `frames` executable
    Tests/                         the tests, one target for each target above
  source/tracking/         the Swift package of the tool tracking/track, which build.sh puts in packs/tracking,
                           and in Tests/tools/follow/ the check of tracking/follow on recorded output
  source/ocr/              the Swift package of the tool ocr/recognize, which build.sh puts in packs/ocr,
                           and in Tests/tools/find-text/ the check of ocr/find-text on recorded output
  source/text/             in Tests/tools/counter/ the check of text/counter, a script kept in packs/text
  source/graphics/         the pinned JavaScript libraries of graphics/render, which build.sh copies into packs/graphics,
                           and in Tests/ its checks, which render in Chrome
  source/tool-support/     what the tools of tracking and ocr share: the Swift package ToolSupport, which runs frames
                           commands, reads the picture stream and reads and writes JSON, and which the two packages
                           above depend on by path, python/tool_support.py, which the two build.sh copy beside
                           tracking/follow and ocr/find-text, and recording/, whose record.sh records the output
                           the two checks run on from the real frames, on media rendered from recording/media/
```

## Order of work

1. The contract as data: key tables, the base theme, presets, spans and easing. Pure data with easy unit tests.
2. Resolve and `timeline`: templates, packs, areas and points, text layout and the time plan without rendering, tested against [FRAMES-8](../spec/FRAMES-8/SPEC.md).
3. Evaluate: display lists at a time and the mix plan, tested as data without drawing.
4. The first roles, `avfoundation` and `quartz`: the decoder, the renderer (pictures, paths, glyphs, adjustments, filters, LUTs, blend modes, masks, mattes and track mattes), the mixer, and the encoder for ProRes and H.264. Checked against [FRAMES-24](../spec/FRAMES-24/SPEC.md) with `still` and `sheet`.
5. `transcode`, `probe`, `extract`, `sheet`, `evaluate`, `locate`, `packs`, and the machine output of [FRAMES-23](../spec/FRAMES-23/SPEC.md).
6. The presets of the pack `frames`, the base theme, the packs in `packs/`, the tools of `tracking` and `ocr` among them, and the how-tos.
