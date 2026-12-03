# Measurements

This is not part of the specification. A spec states rules and requirements, and where a bound or a constant takes its value from a measurement, the spec gives that basis in one sentence. This page keeps the measurement itself: what was measured, on what, the numbers, and the spec sentence it supports, or the sentence of a tool's README for a tool of a pack kept in the frames repository, which each entry names on its Supports line. A measurement says what held on the runs made. It binds nothing, and no spec depends on this page or links to it.

The reference machine is an Apple M1 Pro. An entry that names no system version was measured on the macOS that machine ran then, which the entry does not record, and a measurement of a platform component (AVFoundation, VideoToolbox, Core Graphics, Core Image, Dispatch) holds for that system and may not hold for another. A section is kept for each spec that has measurements, in the order of their numbers, and then one for each such pack.

## FRAMES-21

### A render's file bytes

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), "File bytes are not promised, since hardware encoders differ", and the Note on a file's bytes.

On: the reference machine, two renders of one document to an `.mp4` by the same decoder, renderer and conversion.

Numbers: the two files had the same length and differed in the creation and modification times of the movie, track and media headers and in two bytes of the user data message the hardware H.264 encoder writes into the first frame.

### Regions of a page drawn apart

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), "two draws of different regions need not agree to the last value where they overlap", and "The same page, scale and region give the same picture".

On: the reference machine with the `avfoundation` decoder, a page of 400 by 300 points drawn at scale 3.3 as four tiles at whole pixel origins of the same grid, against one draw of the whole page.

Numbers: text set from an embedded font gave the same pixels. An axial gradient differed by up to 3.2e-3 and filled curves by up to 3.9e-3 (1/255). Strokes 0.1 and 0.35 points wide differed by up to 0.208, on 7 % of the pixels and mostly away from the seams (965 of 94740 within 1 pixel of one). A region whose origin is half a pixel off the grid differed by up to 0.996, since it is resampled. Three processes drawing the same page, scale and region gave the same hash.

### The cost of drawing a dense page

Supports: the Note in [Notes](../spec/FRAMES-21/SPEC.md#notes) on what a dense page costs and that a decoder may draw pictures of one document in parallel.

On: the reference machine (10 processors) with the `avfoundation` decoder, a page of 1920 by 1080 points holding 50,000 paths about 30 points across and 2,000 runs of text in 4 fonts.

Numbers: 1.9 s for the whole page at scale 2 (3840 by 2160 pixels), 1.1 s for a region at a 10 times zoom and 1.0 s at scale 1, most of it a fixed cost of about 20 microseconds per object. Paths that span the page cost up to 58 s. 16 draws in parallel from one shared document gave the serial draw's pixels, at about 4 times its throughput on 10 cores.

### AVFoundation's reads and the threads they need

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), the decoder paragraph's "waits on threads of either pool, or as many reads at once on any threads as that pool has threads, hold every thread that work needs, and no read ends" and its pool of 64 threads, and the Note that AVFoundation's reads stop finishing at 64 at once.

On: the reference machine (10 processors, macOS 27.2), whose `sysctl kern.wq_max_constrained_threads` gives 64, the system's count of the threads Dispatch runs its concurrent queues on.

Numbers: with every thread of Swift's shared pool blocked on a semaphore, one AVAssetReader read of a small video on a thread of its own did not finish in six minutes, and with one of the ten free it finished in 0.02 s. Sixty reads at once on a concurrent Dispatch queue held 60 of its 64 threads, AVFoundation's waits to make sample data ready held the other four, and none finished. With 64 threads of such a queue blocked, one read on a thread of its own waited until they were freed. Eighty reads on eighty serial queues finished in 0.3 s. A hundred reads on threads of their own finished in 0.5 s once, and once held 64 threads in those waits and none finished. VideoToolbox made forty H.264 or HEVC compression sessions of 1920 by 1080 at once and encoded a frame with each, 31 of them on a hardware encoder.

### Readers, memory and swap

Supports: the Note in [Notes](../spec/FRAMES-21/SPEC.md#notes) on a resolve that hashes its media, and the alternative of every video's frames as `16-bit float RGBA` in [Alternatives considered](../spec/FRAMES-21/SPEC.md#alternatives-considered).

On: the reference machine (10 processors, 16 GB of memory, macOS 27.2.1), `render` built for release at commit 8a7f742d, H.264 videos of 1920 by 1080 pixels, High profile of 8-bit 4:2:0 made with AVAssetWriter, 180 frames at 30 fps with a key frame every 30, 11 MB each, each shown from a file of its own in a 1280 by 720 sequence of 6 s at the default limit, by `quartz`; and a probe outside frames reading one such video with one AVAssetReader.

Numbers, a reader: one reader decoding 30 frames and keeping the last held 12 MB in the process and 60 MB in VideoToolbox's decoding service given as `8-bit integer Y'CbCr 4:2:0`, and 10 MB and 214 MB given as `16-bit float RGBA`.

Numbers, read as `8-bit integer Y'CbCr 4:2:0`: renders of 8, 16, 24 and 32 such videos shown at once took 5.5, 8.3, 13.8 and 19.3 s, the process's footprint peaked at 0.53, 0.84, 1.12 and 1.39 GB, the decoding service's at 0.49, 0.96, 1.42 and 1.89 GB, wired memory at 3.8, 4.7, 5.2 and 5.7 GB, no page was swapped out and no reader was closed. 32 readers of 87 MB each by the decoder's cost hold 2.79 GB, and the service held two thirds of what the cost gives.

On, for the numbers below: builds and a way of hashing that frames no longer has, with macOS 27.2, on H.264 videos of 1206 by 2622 pixels and 258 MB each, High 4:4:4 Predictive profile streams of 8-bit 4:2:0, 180 frames by `quartz`.

Numbers, read as `16-bit float RGBA`: while 64 AVAssetReaders decoded in one process, a 65th failed its first frame with AVFoundation's error -11821, Cannot Decode. The measurement of readers the system refuses below saw no refusal at so few readers on any video it read, and did not read these videos.

Numbers, hashing: a resolve that hashed its media in chunks through FileHandle on a thread that drained no pool held every file whole: renders of 8, 16, 24 and 32 such videos shown at once peaked at 5.8, 11.3, 16.7 and 22.2 GB of memory that way, and at 1.6, 3.0, 4.3 and 5.6 GB with each chunk's pool drained.

Numbers, textures and kept pictures: with each chunk's pool drained, a texture kept with each surface and only the pictures of the frame drawn last kept, renders of 8 and 16 such videos shown at once took 19.7 and 31.3 s and peaked at 1.2 and 2.2 GB, against 19.7 and 49 s and 1.6 and 3.0 GB with a texture made for each conversion and four pictures kept for each file. The GPU ran each frame's conversion in 2.7 ms however many videos were shown, and the rest of a conversion's time was its command buffer's wait to be submitted. With 24 such videos read as `16-bit float RGBA` the decoding service held 8.6 GB, the machine's free memory stayed under 100 MB and about 9 GB was swapped out during each render, which took 60 to 70 s with 3.0 GB peak in the process.

### Readers the system refuses

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), "The budget counts memory, and the system's refusal of a reader is not memory", the Note in [Notes](../spec/FRAMES-21/SPEC.md#notes) on the readers the system refused, the alternatives of a fixed count of readers and of taking a refusal as the sign of no room in [Alternatives considered](../spec/FRAMES-21/SPEC.md#alternatives-considered), and the rule that the budget alone bounds the readers open in [The budget](../spec/FRAMES-30/SPEC.md#the-budget).

On: the reference machine, MacBookPro18,3, an Apple M1 Pro of 10 processors and 16 GB of memory, with macOS 27.2.1 (26B131). A probe outside frames opened AVAssetReaders on a video's picture track with the output settings of the decoder's readers, each from a random frame in the first half of the video and reading its first frame, one at a time in one process, and kept them open, until one was refused and then for 5 or 500 openings more. The videos were made with AVAssetWriter, 300 frames at 30 fps with a key frame every 30 (4500 frames for the long one), H.264 and HEVC of 640 by 360 and 1920 by 1080, and ProRes 422 of the same sizes, read as 8-bit Y'CbCr 4:2:0 (`420v`) unless named half floats (`RGhA`). The decoding service's footprint is that of the VideoToolbox decoding service process started for the probe. A run was ended once the machine's swap passed 12 GB, or by hand where named.

Numbers, the count at the first refusal:

| Video | Read as | Readers open at the first refusal |
| --- | --- | --- |
| H.264 640 by 360 | Y'CbCr | 340, in five runs, one of them over 400 copies of the file |
| H.264 640 by 360 | half floats | 340 |
| H.264 1920 by 1080 | Y'CbCr | 304 |
| H.264 640 by 360, another process holding 200 or 330 of the same | Y'CbCr | 286, in each |
| H.264 640 by 360, 300 HEVC 640 by 360 open first | Y'CbCr | 561, 261 of them H.264 |
| H.264 640 by 360, 150 H.264 1920 by 1080 open first | Y'CbCr | 326, 176 of them of 640 by 360 |
| HEVC 640 by 360 | Y'CbCr | none at 1500, the most the run opened |
| HEVC 1920 by 1080 | Y'CbCr | none at 759, ended by hand with 20.5 GB swapped, the service at 38.7 GB at 752 |
| ProRes 422 640 by 360 | Y'CbCr | none past 1028, ended by hand: from the 1020th on, each `startReading` took 15 s |
| ProRes 422 1920 by 1080 | Y'CbCr | none at 358, ended by swap |
| H.264 1920 by 1080 | half floats | none at 169, ended by swap, the service at 21.1 GB |

Every refusal was the first `copyNextSampleBuffer` failing at once, with AVFoundationErrorDomain -11821, Cannot Decode, underlying -12137, after `startReading` had succeeded. Over 501 refusals in a row at 340 open of H.264 640 by 360, in two runs, a refused opening took 7.65 and 7.76 ms on average (p99 15.2 ms), against 18.7 and 17.8 ms for a successful opening and its first frame, and the process's footprint grew by 20.0 and 23.6 KB a refusal. The decoding service held about 1.8 GB at 340 open of H.264 640 by 360, and 10.5 to 10.6 GB at 304 of 1920 by 1080.

Numbers, readers already open: readers of H.264 640 by 360 opened to a count and read 10 frames each, then opened on until refused and read again, with every frame's checksum compared with that of the same frame read alone. Opened to 300, 320, 330 or 335 first, every reader read on past the refusal at 340. Opened to 100 or 200 first, 141 and 101 of the 340 failed once the rest were opened to the refusal. Opened from none to the refusal at once, 85 to 323 of the 340 failed, in five runs, each after at most 8 frames, and the one run that watched the decoding service saw it stop and start again. Of H.264 1920 by 1080, 284 of 304 failed after a burst from none to the refusal, and 2 and 6 after bursts from 250 and 300. No frame read in any run gave another checksum than the file's.

Numbers, room after a refusal: in 30 cycles at 311 to 340 open, and 5 more at 336 to 340, of opening until refused, closing one other reader and opening again, every opening again failed, each tried 12 times over 3.9 s. Closing one reader at a time after a refusal at 340, openings failed until 302 were open, 38 fewer. Closing 20 after a refusal at 340, at 320 open, no reader opened, after waits of none, 2 and 10 s; closing 20 more, at 300, 38 to 40 opened, after waits of none, 2, 10 and 30 s. With no refusal before, closing 20 of 320 let 38 open.

Not measured: another machine or system version, H.264 of other profiles or of 1206 by 2622 and larger pictures, the readers of a render of frames rather than of the probe, and whether the count follows a resource the system states.

### Frames a reader holds in the decoding service

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), the decoder paragraph's cost of a reader, 28 frames given as Y'CbCr and 23 given as `16-bit float RGBA`.

On: the reference machine (10 processors, 16 GB of memory), each reader decoding a video with 30 frames read and the last kept, counted in frames of the stored size in the form the reader gives, the videos made with AVAssetWriter, 180 frames at 30 fps; and a render of 8 H.264 videos as in the record above.

Numbers, with macOS 27.2.1:

| Video | Given as Y'CbCr | Given as `16-bit float RGBA` |
| --- | --- | --- |
| H.264, 1920 by 1080 | 20.2 (`420v`) | 13.5 |
| HEVC of 10 bits, 1920 by 1080 | 14.3 (`x420`) | 14.0 |
| ProRes 422, 1920 by 1080 | 8.5 (`x422`) | 17.4 |
| ProRes 4444, 1920 by 1080 | | 22.8 |

A render of 8 H.264 videos of 1920 by 1080 pixels read as `8-bit integer Y'CbCr 4:2:0` held 62 MB a reader in the service, 21.0 such frames.

Numbers, with macOS 27.2, on other videos of the same kinds:

| Video | Given as Y'CbCr | Given as `16-bit float RGBA` |
| --- | --- | --- |
| H.264, 1206 by 2622 | 26.8 (`420v`) | 13.2 |
| H.264, 1920 by 1080 | 17.5 (`420v`) | 12.5 |
| HEVC of 10 bits, 1920 by 1080 | 13.1 (`x420`) | 13.0 |
| ProRes 422, 1920 by 1080 | 6.4 (`x422`) | 15.0 |
| ProRes 4444, 1920 by 1080 | | 18.4 |

A render of 8 videos of 1206 by 2622 pixels read as `8-bit integer Y'CbCr 4:2:0` held 132 MB a reader in the service, 27.8 such frames. The cost's 28 is the most of the numbers given as Y'CbCr, 27.8, and its 23 the most given as `16-bit float RGBA`, 22.8, each rounded up.

### A surface read by `quartz`

Supports: [Pictures](../spec/FRAMES-21/SPEC.md#pictures), "a role that reads pixels reads a surface's where they lie, with no copy and no conversion", and the Note on drawing a surface through a Core Graphics image.

On: the reference machine, `render` built for release at commit 8a7f742d, 180 frames of a 1920 by 1080 H.264 video tagged Display P3 filling a 1920 by 1080 sequence under a title; and, for the path through a Core Graphics image, a build that had it, on 180 frames of a 1206 by 2622 Display P3 recording conformed to fill 1080 by 1920 under a title.

Numbers: `quartz` resampling the decoder's surface from a Core Graphics image of its memory had Core Image copy it into a surface of its own on every frame, a fifth of the time it drew, and keep those copies, so the render of the 1206 by 2622 recording peaked at 4.6 GB, against 0.3 GB reading the surface where it lies. Reading the surface where it lies, two renders of the 1920 by 1080 video took 1.73 and 1.70 s, their drawing 1.30 s each, and the process peaked at 0.3 GB.

### VideoToolbox's conversion of Y'CbCr against the formulas

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), the decoder taking a video's Y'CbCr to R'G'B' itself, and the Note on VideoToolbox's gain.

On: the reference machine, 8-bit narrow range Y'CbCr converted by VideoToolbox to `16-bit float RGBA`, and H.264 videos of 1206 by 2622 pixels.

Numbers: 100% white, Y' 235, came out 1.0039, and the 75% colour bars of BT.709 and of BT.601 up to 0.0039 from the formulas' values for their code values, mostly above them by a gain of about 1.0042, and black as 0. On the H.264 videos the decoder's conversion and VideoToolbox's differ by 0.0032 to 0.0040 in the mean and at most 0.0106 at the edges of colours, where the chroma filters differ as well.

### Two clips of one file

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), a reader and the step of its reading ahead belonging to a play and not to its file, and the alternative of several readers on a file chosen by position in [Alternatives considered](../spec/FRAMES-21/SPEC.md#alternatives-considered).

On: the reference machine with macOS 27.2, `render` built for release at commit 06372c29, whose decoder kept one reader and one reading ahead for each file, and at commit 46218959, whose decoder keeps them for each play, at the default limit. The documents are 195 frames at 30 fps of 1920 by 1080, showing tiles of 356 by 200 of videos of 640 by 360 pixels given as Y'CbCr: d1 two clips of one file at the same `in` and `at`, d2 two clips of one file at `in` 0 and 1.1 s, looped, d3 two at `in` 2.2 and 0 s, looped, d4 two at `in` 0 and 0.86 s for 3 s with no loop, d5 one clip, and a scene of 16 looped tiles of 8 files, each file in two clips, four of them at the same `in` and `at` in both and four at two `in`s. Each render started at 66 % free by `memory_pressure`, one at a time.

Numbers:

| Document | Frames read | Decoded, one reader a file | Opened again, one reader a file | Decoded, one reader a play | Opened again, one reader a play |
| --- | --- | --- | --- | --- | --- |
| d1 | 186 | 187 | 1 | 187 | 1 |
| d2 | 364 | 5506 | 272 | 366 | 2 |
| d3 | 357 | 1786 | 292 | 359 | 3 |
| d4 | 180 | 4590 | 89 | 182 | 0 |
| d5 | 186 | 187 | 1 | 187 | 1 |

The scene of 16 tiles took 18.4 s with one reader a file and 6.0 s with one a play. Its four files shown at the same `in` and `at` in both clips decoded one frame more than they read under either build, and the four shown at two `in`s decoded 1786 to 5505 frames with one reader a file and 359 to 365 with one a play, opening a reader again 260 to 292 times against 2 or 3. The budget's `readers` peaked at 77 MB with one reader a file and 116 MB with one a play, 12 readers of 9.7 MB against 8, since a play whose frames the renderer holds from the other play opens none, and the process's peak footprint was 391 MB and 398 MB, its most resident 369 MB and 365 MB. What the decoding service held was not measured. Built at commit 6e89a9b3, whose decoder ends a play with the first frame drawn that does not show it, the five documents and the scene read, decoded and opened readers again as many times as with one reader a play, the budget's holders peaked at the same bytes, the scene took 5.9 s under both builds, and frames taken every 0.5 s of each output gave the same bytes as at commit 46218959.

### Fifty cuts of one file

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), a play over once a frame drawn does not show it, and the alternative of a play's reader and its frame read ahead kept with no word from the renderer in [Alternatives considered](../spec/FRAMES-21/SPEC.md#alternatives-considered).

On: the reference machine with macOS 27.2, `render` built for release at commit 46218959, whose decoder kept a play's reader until the bound closed it and its frame read ahead until the run ended, and at commit 6e89a9b3, whose decoder ends a play with the first frame drawn that does not show it, at the default limit. The document is 300 frames at 30 fps of 1920 by 1080, a storyline of 50 cuts of 0.2 s of one video of 640 by 360 pixels given as Y'CbCr, each cut at an `in` 0.37 s after the one before it, wrapped at 4.6 s. Each render started at 68 % free by `memory_pressure`, one at a time, once with each build.

Numbers:

| Build | `readers` peak | `readAhead` peak | `turns` peak | Frames read | Decoded | Opened again | Seconds |
| --- | --- | --- | --- | --- | --- | --- | --- |
| plays kept | 464 MB | 92 MB | 0 | 300 | 350 | 0 | 4.7 |
| plays ended | 19 MB | 1.8 MB | 0 | 300 | 350 | 0 | 4.7 |

With plays kept, `readers` grew by a reader of 9.7 MB with each cut until the bound's 48, and `readAhead` by a frame of 1.8 MB with each cut, to 50. With plays ended, `readers` peaked at two readers, the cut a frame shows and the cut the frame before it showed, and `readAhead` at one frame. The budget peaked at 597 MB against 62 MB, and the process's peak footprint was 407 MB against 285 MB, its most resident 340 MB against 294 MB. Each build decoded 50 frames more than it read, as many as the cuts. The 100 frames taken every 0.1 s of the two outputs gave the same bytes.

### A video of uneven frame intervals

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), the decoder reading ahead only the frames it is told are asked next, and the alternative of reading ahead the frame as far on from the frame read as that frame is from the one before it in [Alternatives considered](../spec/FRAMES-21/SPEC.md#alternatives-considered).

On: the reference machine with macOS 27.2, `render` built for release at commit 8b1d4350, whose decoder read ahead the frame a steady step would ask next, and at commit 6ec6c57f, whose decoder reads ahead the frames the renderer tells it the next frame asks, with the `metal` renderer at the default limit. The document is 297 frames at 30 fps of 1206 by 2622, one clip of one H.264 video of that size: a video of 431 frames in 10 s whose intervals lie between 8 ms and 30 ms with a pause of 0.1 s to 0.4 s after about one frame in fifty and a key frame every 0.5 s, and a video of 297 frames at a constant 30 fps. Each render ran three times, the builds in turn, one render at a time. The build at commit 8a7f742d, with macOS 27.2.1, rendered the same document at 1920 by 1080 from videos of that size and the same timing, three times each.

Numbers:

| Video | Build | Seconds | `decode` seconds | Frames read | Decoded | Opened again |
| --- | --- | --- | --- | --- | --- | --- |
| uneven intervals, 1206 by 2622 | step guessed | 2.39 to 2.50 | 1.42 to 1.43 | 251 | 597 | 76 |
| uneven intervals, 1206 by 2622 | frames told | 2.23 to 2.35 | 0.11 to 0.12 | 251 | 431 | 0 |
| constant 30 fps, 1206 by 2622 | step guessed | 2.29 to 2.31 | 0.16 to 0.17 | 297 | 297 | 0 |
| constant 30 fps, 1206 by 2622 | frames told | 2.30 to 2.32 | 0.17 | 297 | 297 | 0 |
| uneven intervals, 1920 by 1080 | frames told | 0.89 to 1.00 | 0.11 to 0.12 | 214 | 424 | 0 |
| constant 30 fps, 1920 by 1080 | frames told | 0.93 to 0.98 | 0.11 | 297 | 297 | 0 |

With the step guessed, the frame read ahead was often past the frame asked next, since the frames a 30 fps output asks of the uneven video lie 1 to 4 frames apart, and the play's reader, moved past it, was opened again at the key frame before, 76 times in 297 frames. With the frames told, every frame of the video up to the last one asked was decoded once. The frames taken every 0.1 s of each pair of outputs gave the same bytes. Two documents of the demonstration reel, sixteen videos on screen at once and an edit of ten cuts, took the same time with each build, 7.6 s and 7.5 s, and 91.4 s and 93.0 s.

### A turn's frames told against guessed

Supports: the rule that a turn keeps the frames the play was told it asks in [Rules](../spec/FRAMES-21/SPEC.md#rules), and the alternative of guessing them by the step in [Alternatives considered](../spec/FRAMES-21/SPEC.md#alternatives-considered).

On: the reference machine with macOS 27.2.1, `render` built for release at commit 8a7f742d, whose turn kept the frames after the one asked by the step from the frame asked before, and a build whose renderer tells the decoder the media frames the 8 frames drawn next ask, a turn keeping those. 16 tiles of 1920 by 1080 H.264, each its own file, 297 frames at 30 fps, of a video of uneven intervals (431 frames in 10 s) and of one of a constant 30 fps, at limits of 1 GB and 1.5 GB, where readers are closed and plays take turns, and at the default, twice each.

Numbers:

| Video | Limit | Turn's frames | Seconds | Readers opened again | Frames decoded | Frames read |
| --- | --- | --- | --- | --- | --- | --- |
| uneven intervals | 1 GB | guessed | 47.9, 46.6 | 1266, 1266 | 18788, 18740 | 3424 |
| uneven intervals | 1 GB | told | 21.1, 20.9 | 493, 492 | 6268, 6262 | 3424 |
| uneven intervals | 1.5 GB | guessed | 35.1, 37.0 | 854, 923 | 14983, 15668 | 3424 |
| uneven intervals | 1.5 GB | told | 18.9, 18.4 | 330, 322 | 6464, 6459 | 3424 |
| uneven intervals | default | guessed | 12.4, 12.6 | 0 | 6784 | 3424 |
| uneven intervals | default | told | 11.2, 11.1 | 0 | 6784 | 3424 |
| constant | 1 GB | guessed | 26.0, 25.5 | 591, 591 | 4752 | 4752 |
| constant | 1 GB | told | 23.2, 23.3 | 591, 591 | 4752 | 4752 |
| constant | 1.5 GB | guessed | 23.2, 22.9 | 430, 414 | 4752 | 4752 |
| constant | 1.5 GB | told | 20.8, 20.8 | 420, 421 | 4752 | 4752 |
| constant | default | guessed | 12.7, 13.3 | 0 | 4752 | 4752 |
| constant | default | told | 11.7, 11.6 | 0 | 4752 | 4752 |

The uneven video's play asks 214 of its 431 frames, so a reader that stays open decodes about two frames for each it gives, 6784 for 3424 at the default. With the frames told, a render that takes turns decodes no more than that, and with the guess it decoded 2.3 to 3 times as many. The two sets of runs were hours apart, and the renders at the default, which take no turn, were about a tenth faster on the second.

### Alternatives considered

Supports: the reasons [Alternatives considered](../spec/FRAMES-21/SPEC.md#alternatives-considered) gives.

- Every picture converted on the CPU: 95 % of a render's time on a 1920 by 1080 Display P3 video under a title, 8.0 s of 8.5 s, against a render of 1.7 s converted on the GPU.
- Core Graphics at `medium` interpolation: where a picture's antialiased edge and its cut to `dest` met, a pixel covered 0.624 came out 0.388 and the edge lay a quarter of a pixel inward. Core Image's bilinear sampling differed from it by up to 0.44 in a component on a detailed still scaled by 0.625 and 1.375.
- The corner pin's definition for every picture: its warp cost 17 to 23 ms a frame at 1024 by 1024.
- A picture converted on the GPU copied out as a bitmap: the copy cost a 1206 by 2622 frame 2.3 ms against 0.7 ms for its conversion.
- Every video's frames as `16-bit float RGBA`: about 214 MB in the decoding service for a reader decoding an H.264 video of 1920 by 1080 pixels, against about 60 MB for the same reader given 8-bit 4:2:0.
- Closing the reader read longest ago with no turns: a render of 64 videos of 320 by 180 pixels shown at once, 240 frames, took 73.1 s that way, 31 s with a reader open on each and 25.0 s with turns, which opened 515 readers again and decoded each of the 15360 frames it read once.
- Reading ahead up to 32 frames: renders of 16 and 24 videos of 1206 by 2622 pixels shown at once took 31.3 and 70.7 s reading up to 10 frames ahead and 30.8 and 70.0 s reading up to 32, and with up to 32 a render of 64 small videos shown at once had a reader give no frame.
- Several Metal command queues: a render of 24 videos of 1206 by 2622 pixels took 131 s with four queues against 121 s with one, and 129 s of system time against 90 s.

## FRAMES-24

### A video frame converted by the decoder on the GPU and on the CPU

Supports: [Tolerances](../spec/FRAMES-24/SPEC.md#tolerances), the `avfoundation` decoder's conversion on the GPU within 2⁻¹⁰ × max(1, |v|) of the CPU's, mean within 2⁻¹⁸.

On: the reference machine with the `avfoundation` decoder, three frames each of 640 by 360 gradients, values from -0.05 to 1.05, written as HEVC Main 10 in `display-p3` and `rec2020` and as 8-bit H.264 in `rec709` and `srgb`; and a frame of a 1920 by 1080 Display P3 video rendered with a title to a 16-bit PNG.

Numbers: the largest difference of a component over max(1, |v|) was 9.7e-4 in `display-p3` and `rec2020`, one step of a half float just above 1, and 4.9e-4 in `rec709`. The mean difference was at most 3.8e-7. `srgb`, whose conversion is the identity, gave the same bits. The video's frame differed in 1035 of its 8.3 million components, by at most 32 codes of 16 bits, a step of a half float just under 1. Two conversions of a frame on the GPU gave the same bytes.

### `metal` against `quartz` on the same display lists

Supports: [Tolerances](../spec/FRAMES-24/SPEC.md#tolerances), a renderer against `quartz` within 2⁻⁹ × max(1, |v|) per component, 2⁻¹² on average, and edges within 1/64 of a pixel; and the rule that a role gives the same bytes on every run.

On: the reference machine, twenty-three frames of nineteen cases, of 160 by 90 pixels, 400 by 20 for motion blur and 1024 by 1024 for the corner pin: a video under a moving title, in the encoded and the linear form; a still scaled down, half transparent and in `screen`; a detailed still scaled by 0.625 and by 1.375, one turned by 17 degrees, ones scaled by 0.25 and by 3, and one at its own size moved by part of a pixel; pictures with rounded corners, a border and a shadow, one turned and half transparent and one casting its shadow from outside the frame; a detailed still filtered by temperature, contrast and exposure, one blurred, and a video with rounded corners, a border and a shadow blurred and warmed; a still through a LUT; a still scaled by 0.75, turned by 23 degrees, half grey by a mix and sharpened; an adjustment with a mix and one with a feathered mask and an opacity over a filtered video under a title; the edges of a still scaled by 1.375 at fractional positions; hard edges of a shape and of a picture at positions of 3/8 and 5/8 of a pixel; shapes with a stroke, rounded corners, a shadow and a feathered mask; an adjustment cut by a track matte; a crossfade between a detailed video and a detailed still at a quarter, a half and three quarters of the way; a corner pin; and motion blur.

Numbers, agreement: the largest difference of a component over max(1, |v|) was 1.6e-3 on the adjustments over the filtered video, the same on `quartz`'s drawing of them into layers, and at most 9.8e-4, one step of a half float at 1, on every other case, at flat pixels in the linear form and at others in the crossfade, the turned still and the filtered and decorated pictures. The mean difference was at most 1.3e-4 at flat pixels and 1.2e-4 at the others, both in the crossfade. Alpha differed nowhere, and every edge lay at the same position in both. By kind of picture:

| Pictures | How `metal` draws them | Largest difference | Mean |
| --- | --- | --- | --- |
| Resampled pictures | on the GPU by the kernel `quartz` resamples with | 9.7e-4 turned, 4.9e-4 upright | at most 9.7e-6; edges the same |
| Rounded corners, border, shadow | covered, bordered and shadowed on the GPU from what the rasteriser of `quartz` draws | 9.8e-4 | 2.9e-5 |
| Filtered pictures | one Core Image image on both renderers, which `metal` lays as it is and `quartz` renders and draws | 9.8e-4 | 1.1e-5 upright, 1.0e-4 turned and half transparent |
| Adjustments | filtered on the GPU frame below them | 1.6e-3 | 3.0e-5; the one cut by a track matte not at all |
| Shapes, corner pin, motion blur | by the drawing of `quartz` into a layer | 4.9e-4, the rounding of the layer | |

Numbers, repeated runs: `metal` gave the same bytes for each of these frames drawn again by one renderer and by a new renderer on a new decoder in every run measured: 200 rounds of the twenty-three frames in each of five processes, two alone, two beside a `quartz` and a `metal` renderer drawing the same frames on another thread, and one beside those and three processes rendering 1080 by 1920 videos, 46,000 frames in all; the frames of 132 fresh processes, 30 of them with every kernel compiled anew; and 90 runs of the determinism and agreement tests together in fresh processes. `quartz` gave the same bytes for 9,200 frames drawn the same way beside the same thread. The frames of two processes differed only where the H.264 videos each process writes for these cases differed: the hardware encoder may write other bits for the same pictures, and one video kept and decoded in 30 processes gave the same bytes in each. A video frame converted on the CPU differs from the GPU's conversion by one step of a half float at one to three pixels of eleven of these frames, within every tolerance against `quartz`.

### The time each renderer takes to draw a frame

Supports: [Rules](../spec/FRAMES-21/SPEC.md#rules), "The renderer defaults to `metal`", and [Pictures](../spec/FRAMES-21/SPEC.md#pictures), "`metal` keeps each from the frame that drew it to the frame after and draws again only what changed" and "the mean is summed over the pixels the other items cover".

On: the reference machine with macOS 27.2, `render` built for release at commit 3a6a565f, each document rendered once by each renderer to a ProRes master at the default limit with nothing else running. Each document is 120 frames at 30 fps of 1920 by 1080 over one H.264 video of that size, but for the one of a solid alone. The time is the report's `draw` stage for the 120 frames, in seconds.

Numbers:

| Document | `quartz` | `metal` |
| --- | --- | --- |
| The video alone | 0.79 | 0.14 |
| A solid alone | 0.38 | 0.18 |
| A rect that stays, over the video | 0.81 | 0.15 |
| A title that stays | 0.81 | 0.16 |
| A small moving rect | 0.81 | 0.22 |
| A moving title | 0.81 | 0.23 |
| A moving rect of the whole frame at half opacity | 1.65 | 0.60 |
| Eight moving rounded rects | 0.85 | 0.54 |
| A moving ellipse of 900 pixels with a gradient | 1.14 | 0.64 |
| A moving picture in picture of a second video | 1.10 | 0.42 |
| The video under an ellipse mask that stays | 1.79 | 0.34 |
| A moving picture in picture under a feathered mask | 2.42 | 0.67 |
| The video under a track matte of a second video | 2.02 | 1.64 |
| The video on a corner pin | 2.53 | 0.42 |
| A rect on a corner pin | 2.10 | 0.41 |
| A fade between two videos | 1.58 | 0.16 |
| A push between two videos | 1.55 | 0.26 |
| A wipe between two videos | 1.11 | 0.36 |
| A zoom between two videos | 1.83 | 0.24 |
| A moving rect with motion blur of 16 samples | 12.63 | 1.61 |
| A moving picture in picture with motion blur of 16 samples | 17.42 | 2.82 |

A build of `metal` that drew a nested list, a picture with a corner pin and a frame of sample lists with the drawing of `quartz` took 12.93 s for the rect with motion blur, 17.98 s for the picture in picture with motion blur, 2.77 s for the video on a corner pin and 1.11 s for the fade. One that summed the sample pictures over the whole frame took 3.78 s and 4.39 s for the two with motion blur. One that drew every layer of Core Graphics again on each frame and handed it to Core Image as a bitmap took 0.65 s for the solid alone, 2.31 s for the video under the mask that stays and 1.51 s for the rect of the whole frame.

At commit f6823722, the median of three for `metal`: 0.22 s for the video in a frame with corners of 48 pixels that stays, 0.27 s for it with a border of 12 pixels as well, and 0.61 s for the moving picture in picture with corners of 24 pixels, 0.59 s without them. A build that drew a picture's rounded corners and border again on each frame took 0.75 s and 1.48 s for the first two. A mask that moves, the ellipse of the mask that stays moved across the frame, took 1.60 s against 0.37 s where it stays, and a second video wiped in over the whole of it 0.76 s against 0.37 s without the wipe, since a coverage that changes is drawn again on each frame.

At commit 7da52bbf, which reads a video frame once for all the samples of a frame and has the resampling kernel extend the source's edge pixels itself, the median of three for `metal`: 1.96 s for the moving picture in picture with motion blur of 16 samples against 3.72 s at commit 195d1422, and 3.13 s against 4.78 s for it turning as it moves. The video alone took 0.15 s at both, the picture in picture without motion blur 0.32 s against 0.35 s, the moving rect with motion blur 1.70 s against 1.71 s and a title that stays as a track matte 0.33 s against 0.34 s, and stills of the six at 0.5 s, 1.7 s and 2.9 s were the same to the byte at both.

### A picture of pixels resampled against its definition

Supports: [Rules](../spec/FRAMES-24/SPEC.md#rules), "A picture of pixels is resampled by its definition": each component within 2⁻⁹ × max(1, |v|) of the definition in double precision, 2⁻¹² on average.

On: the reference machine, the set that rule names, on `quartz` and `metal`, against the definition evaluated in double precision.

Numbers: `quartz` and `metal` gave the same values, each component within 4.9e-4 of the definition at every scale and turn, a quarter of the bound, within 1.5e-4 on average turned by 17 degrees at scale 1, and at most 1.3e-4 upright. Each edge of the picture scaled by 1.375 and at its own size lay within 2.5e-4 of a pixel of its geometric position.

### A frame converted by the encoder on the GPU and on the CPU

Supports: [Tolerances](../spec/FRAMES-24/SPEC.md#tolerances), the `avfoundation` encoder's conversion on the GPU within one code value of the CPU's.

On: the reference machine with the `avfoundation` encoder, a 512 by 96 frame of half floats whose unpremultiplied colours run from -0.25 to 1.25 at alphas from 0 to 1, in `srgb`, `display-p3`, `rec2020` and `rec709`, at eight bits, as a delivery is written, and at sixteen, as a master is, with alpha kept and dropped.

Numbers: a code value converted on the GPU differed from the CPU's by at most 1, in at most 1.9 percent of the values, in `display-p3`, and in none at eight bits in `srgb`, `rec2020` and `rec709`. Two conversions of the frame on the GPU gave the same bytes.

## FRAMES-26

### AVFoundation's output of HDR video

Supports: [Media](../spec/FRAMES-26/SPEC.md#media), the decoder reading HDR video as PQ and converting it by frames' formulas, and the Note on AVFoundation's linear output.

On: the reference machine, HDR video read through AVFoundation as linear and as PQ output.

Numbers: in the linear output, PQ at 203 cd/m² read as 2.0 and HLG at 0.75 as 3.17, scene light, where BT.2408 display light gives 1. The PQ output agreed with BT.2408.

### AVFoundation's tone mapping against the BT.2390 EETF

Supports: the alternative of tone mapping by the platform in [Alternatives considered](../spec/FRAMES-26/SPEC.md#alternatives-considered).

On: the reference machine, AVFoundation's conversion of HDR to SDR.

Numbers: it mapped 203 cd/m² to 0.89, where the BT.2390 EETF from 1000 cd/m² gives 0.898.

### Core Graphics drawing a page's colour spaces

Supports: the Note in [Notes](../spec/FRAMES-26/SPEC.md#notes) that a page's tagged colour is as exact as its renderer's colour management.

On: the reference machine, Core Graphics drawing into an extended sRGB or an extended linear floating point context.

Numbers: DeviceRGB and DeviceGray within 2e-8 of `srgb`; a Display P3 profile within 6.3e-5 of linear light; the sRGB profile within 6e-8 of `srgb`. A pure power curve at 2.4 drawn with a linear segment at black, max(x^g, x / 16), 3.2e-3 of linear light from the power. An RGB profile whose tone curves are the inverse of BT.709's camera curve drawn as BT.1886, 8.8e-2 from the image formula. Lab taken to XYZ relative to D50 whatever its `WhitePoint`, its `Range` mapped onto [-127.5, 127.5], 0.15 from ISO 32000-1 at the default range.

## FRAMES-27

### Carrying a picture onto a corner pin

Supports: the corner pin bounds of [FRAMES-24](../spec/FRAMES-24/SPEC.md#rules), "A picture carried onto a corner pin is area sampled", and the Note in [Notes](../spec/FRAMES-27/SPEC.md#notes) on what separates one sample per pixel from area sampling.

On: the reference machine, half float premultiplied pictures, the set FRAMES-24 names, against the mean of [What a renderer holds](../spec/FRAMES-27/SPEC.md#what-a-renderer-holds) taken over at least 16 × 16 samples per output pixel, more where neighbouring samples would land over a quarter of a source pixel apart.

Numbers:

| Method | Worst | Average on the grid under the steep corner pin | Checkerboards, worst and average | Time a frame |
| --- | --- | --- | --- | --- |
| Core Image's `CIPerspectiveTransform`, one bilinear sample at each output pixel's centre | 0.246 on the checkerboard under the mild corner pin, 0.444 under the steep one, 0.769 on the grid under the steep one | 0.069 | | |
| The picture rastered smaller first, or filtered with Lanczos first | | 0.146 to 0.187 | | |
| A Metal kernel of 4 × 4 subsamples, each a trilinear read from a 2 × 2 box pyramid, levels transparent past the edge | 0.075 on the grid | 0.003 | 0.025 and 0.0002 | 10 to 14 ms |
| The Quartz renderer's kernel, levels with edge pixels repeated outward and subsamples weighted by coverage, on the set as FRAMES-24 writes it in y-down pixels | 0.077 on the grid | 0.003 | 0.025 and 0.0002 | 17 to 23 ms |
| An n × n kernel without a pyramid, n adapted to the local shrink | 0.025 on the grid | 0.002 | | up to 48 ms |

The Metal kernel gave the same bytes over 20 renders and three processes. Its levels, transparent past the source's edge, darkened what lies just inside the edge under minification. Through the whole path, with the list that holds the still rastered at the stretch held to the pixel limit, below 1 under the mild corner pin and about 1.41 under the steep one, the result was 0.16 to 0.27 from the mean at worst, and on the grid 0.016 on average under the mild corner pin and 0.008 under the steep one. With the list at its own size, every case was within the bounds.

## FRAMES-28

### The limiter's true peak over its ceiling

Supports: the limiter check of [FRAMES-24](../spec/FRAMES-24/SPEC.md#rules), a `truePeak` at most the ceiling plus 0.05 dB, and the range of `lookahead` from 0.0015 in [Limiter](../spec/FRAMES-28/SPEC.md#limiter).

On: the limiter at a `ceiling` of -1, the output's `truePeak` read by frames' meter from the output's own samples.

Numbers: at a `lookahead` of 0.0015, 0.005 and 0.05 and a `release` of 0.000001, 0.1 and 1, the five signals of the limiter check of FRAMES-24 read at most 0.019 dB over the ceiling, on the noise bursts at a `lookahead` of 0.0015 and a `release` of 0.000001, and under 0.004 dB over it from a `lookahead` of 0.005. Other sounds (sines from 50 Hz to 0.45 of the sample rate, square waves, clicks, white noise and noise bursts up to 50 dB over full scale, and a dense mix 8 dB over full scale, at a `release` from 0.000001 to 1) read at most 0.025 dB over, on white noise 50 dB over full scale at a `lookahead` of 0.0015 and a `release` of 0.000001. With a look-ahead of one sample or none the output read up to 2 dB over the ceiling.

### A limited mix on another meter

Supports: the Note in [Limiter](../spec/FRAMES-28/SPEC.md#limiter) that another meter interpolates otherwise than the four points of the Annex 2 filter.

On: mixes limited by frames' limiter, read with a 16 times interpolator.

Numbers: the mixes read up to 0.23 dB above their ceiling, and the same mixes limited 0.25 dB lower read under the ceiling there.

## FRAMES-29

### The cost of motion blur

Supports: the Note in [Notes](../spec/FRAMES-29/SPEC.md#notes) that a frame's time and display list grow with N.

On: `render` built for release on the reference machine with 16 GB, 25 frames of a zooming storyline image, a sliding title under `frames/rise`, a turning rect and a sliding picture in picture clip, all with `motionBlur`, timed from the start of the command to the written master.

Numbers:

| Size | Without motion blur | 16 samples | 64 samples |
| --- | --- | --- | --- |
| 1080p, time a frame | 54 ms | 440 ms | 1648 ms |
| 4K, time a frame | 180 ms | 1652 ms | 6289 ms |
| Display list of the frame at 0.5, either size | 4800 bytes | 80358 bytes | 321383 bytes |

### The order of the sum

Supports: [The mean](../spec/FRAMES-29/SPEC.md#the-mean), the samples summed in order, and the Note on why the order is fixed.

On: pictures of 16-bit floats summed in 32-bit floats and rounded to nearest into 16-bit floats.

Numbers: the same 64 pictures summed in another order differed in a few values in a million by one unit in the last place. The mean of N equal pictures came back exactly for N of 2, 3, 16, 64 and 256, and the mean of pictures that differ lay within one unit in the last place of the exact mean. A sum carried in 16-bit floats went wrong from N of 64.

## FRAMES-30

### A ladder of limits

Supports: the Note on why a reader's cost is charged in [What it counts](../spec/FRAMES-30/SPEC.md#what-it-counts), and the Note on the default of three eighths of the machine's memory in [The option](../spec/FRAMES-30/SPEC.md#the-option).

On: the reference machine (10 processors, 16 GB of memory, macOS 27.2.1) with the programs of a working day open, `render` built for release at commit afba2b4e, a render of N videos at once at a 1280 by 720 sequence, 6 seconds at 30 fps, each video ProRes 4444 of 1920 by 1080 pixels with no alpha, tagged Display P3, made with AVAssetWriter, read as `16-bit float RGBA` from a file of its own. A step started only while `memory_pressure` gave at least 60 % free, the load was under 4 and no compiler ran, and these steps started at 75 to 79 % free. The decoding service's and the process's footprints are the largest of a sample every 250 ms, the service being the instance launchd runs in the render's own domain, the real total the largest sum of the two at one sample, and the lowest free share is read every 2 seconds. A render during which the system swaps runs to its end.

Numbers:

| Limit | Videos | Budget's peak | Decoding service | Process | Real total over the peak | Readers closed | Lowest free | Seconds |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2 GB | 8 | 1.99 GB | 2.03 GB | 0.71 GB | 1.20 | 169 | 68 % | 9.7 |
| 2 GB | 16 | 1.99 GB | 1.44 GB | 1.00 GB | 1.21 | 428 | 70 % | 21.1 |
| 4 GB | 8 | 3.23 GB | 2.92 GB | 1.00 GB | 1.21 | 0 | 57 % | 6.1 |
| 4 GB | 16 | 3.99 GB | 3.57 GB | 1.19 GB | 1.19 | 317 | 42 % | 18.8 |
| 6 GB | 8 | 3.23 GB | 2.91 GB | 0.92 GB | 1.18 | 0 | 55 % | 5.9 |
| 6 GB | 16 | 5.99 GB | 5.39 GB | 1.42 GB | 1.13 | 25 | 35 % | 14.0 |
| 6 GB | 24 | 5.99 GB | 5.11 GB | 1.65 GB | 1.11 | 390 | 45 % | 25.2 |
| 8 GB | 8 | 3.23 GB | 2.96 GB | 1.02 GB | 1.23 | 0 | 53 % | 5.9 |
| 8 GB | 16 | 6.35 GB | 5.64 GB | 1.53 GB | 1.12 | 0 | 34 % | 11.9 |
| 8 GB | 24 | 7.99 GB | 7.11 GB | 1.89 GB | 1.11 | 214 | 25 % | 23.5 |

The decoding service and the process held together 1.1 to 1.2 times the budget's peak. The service alone held 0.7 to 1.0 times it, least where many readers took turns, and with every reader open, 8 videos at 6 GB and 16 at 8 GB, it held 1.02 and 0.99 times what the budget counted of `readers`. No step swapped. With 24 videos, more than either limit holds readers for, three eighths of the machine, 6 GB, left 45 % of the memory free at its lowest and a half, 8 GB, left 25 %.

Numbers, the build before it, at commit 8a7f742d, whose reader given `16-bit float RGBA` cost 19 frames, the steps started at 63 to 65 % free: with every reader open the real total was 1.3 to 1.4 times the budget's peak, and the service held 1.2 times what the budget counted of `readers`. Its render of 24 videos at 6 GB held 7.79 GB, left 25 % free at its lowest and swapped out 0.46 GB, and at 8 GB held 9.70 GB, left 16 % free and swapped out 1.31 GB.

### The process's footprint in the budget

Supports: the alternative of correcting the budget by the process's measured memory in [Alternatives considered](../spec/FRAMES-30/SPEC.md#alternatives-considered).

On: the reference machine with the programs of a working day open, `render` built for release, with macOS 27.2, renders as the ladder's above of 8 and 16 ProRes 4444 videos of 1206 by 2622 pixels, at limits of 2, 4 and 6 GB, without the correction and with it, a reader given `16-bit float RGBA` costing 19 frames. A step started only while `memory_pressure` gave at least 60 % free. The process's and the decoding service's footprints are the largest of a sample every 250 ms, the service being the instance launchd runs in the render's own domain, and the real total is the largest sum of the two at one sample. With the correction, the process's peak is the report's `process`.

Numbers:

| Limit | Videos | Correction | Budget's peak | Process | Decoding service | Real total | Real over the limit | Seconds |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2 GB | 8 | without | 2.00 GB | 1.16 GB | 2.51 GB | 3.11 GB | 1.55 | 18.3 |
| 2 GB | 8 | with | 1.83 GB | 0.97 GB | 2.12 GB | 2.61 GB | 1.31 | 14.9 |
| 2 GB | 16 | without | 2.00 GB | 1.43 GB | 1.47 GB | 2.65 GB | 1.33 | 70.6 |
| 2 GB | 16 | with | 2.00 GB | 1.57 GB | 1.22 GB | 2.63 GB | 1.31 | 65.1 |
| 4 GB | 8 | without | 4.00 GB | 1.07 GB | 4.30 GB | 5.37 GB | 1.34 | 13.5 |
| 4 GB | 8 | with | 3.65 GB | 1.25 GB | 3.20 GB | 4.32 GB | 1.08 | 13.7 |
| 4 GB | 16 | without | 4.00 GB | 1.60 GB | 3.73 GB | 5.20 GB | 1.30 | 76.0 |
| 4 GB | 16 | with | 3.90 GB | 1.82 GB | 3.61 GB | 4.54 GB | 1.13 | 27.7 |
| 6 GB | 8 | without | 4.16 GB | 1.40 GB | 4.40 GB | 5.79 GB | 0.96 | 9.4 |
| 6 GB | 8 | with | 4.16 GB | 1.33 GB | 4.39 GB | 5.68 GB | 0.95 | 9.6 |
| 6 GB | 16 | without | 5.98 GB | 2.07 GB | 5.34 GB | 7.02 GB | 1.17 | 37.7 |
| 6 GB | 16 | with | 5.69 GB | 1.97 GB | 4.32 GB | 6.18 GB | 1.03 | 21.0 |

The largest uncounted memory a reading gave was 0.57 to 1.18 GB, most of it the readers' share in the process ("CoreMedia Memory Pool", 568 MB for 8 readers at 4 GB) and the IOSurfaces of the process (644 MB there). At 6 GB with 8 videos every reader stayed open, and the service held 4.39 GB where the budget counted 3.58 GB of readers and no turns, 1.23 times. At 2 GB the floors, 0.84 GB for 8 videos and 1.22 GB for 16, and the uncounted memory together came near the limit, so the render held its floors. No step swapped.

### Where the process's and the service's memory are counted

Supports: the alternatives of a limit that bounds what a run really uses and of correcting the budget by the process's measured memory in [Alternatives considered](../spec/FRAMES-30/SPEC.md#alternatives-considered).

On: the reference machine, a program of its own that reads `task_info` with `TASK_VM_INFO` and `proc_pid_rusage`, and holds IOSurfaces of 1920 by 1080 half floats or the frames of an AVAssetReader of one of the ladder's videos read as half floats; the reading's time is from an earlier run.

Numbers: a reading of the process's footprint took 718 ns, and gave 140.1 MB where `footprint` gave 140 MB. 20 IOSurfaces of 15.8 MB written by the process raised its footprint from 2.6 MB to 319.3 MB, and their release lowered it to 2.6 MB at once. 30 decoded frames of 15.8 MB held by the program left its footprint at 89 MB while its decoding service held 820 MB; the reader cancelled, the program's footprint fell to 6 MB and the service's to 20 MB. Two such programs and QuickTime Player had an instance of the service each, each in its client's launchd domain, and the system held the terminal responsible for both programs' instances.

### Renders of 16 videos by the budget's count alone

Supports: the Note on the default of three eighths of the machine's memory in [The option](../spec/FRAMES-30/SPEC.md#the-option), and a lower limit holding a run to less in the [Summary](../spec/FRAMES-30/SPEC.md#summary).

On: the reference machine with the programs of a working day open, `render` built for release at commit 691fe2fd, whose budget counts sizes and the readers' cost and measures nothing, with macOS 27.2, a render as the ladder's above of 16 ProRes 4444 videos of 1206 by 2622 pixels at 4 GB and at the default, 6 GB. Each step started at 66 and 64 % free by `memory_pressure`. The process's and the decoding service's footprints are the largest of a sample every 250 ms, the real total the largest sum of the two at one sample, and wired memory and the lowest free share are read every 2 seconds.

Numbers:

| Limit | Budget's peak | Process | Decoding service | Real total | Most wired | Lowest free | Swapped out | Readers closed | Seconds |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 4 GB | 4.00 GB | 1.93 GB | 4.06 GB | 5.06 GB | 6.48 GB | 34 % | 0 | 2061 | 48.4 |
| 6 GB | 5.98 GB | 2.17 GB | 4.69 GB | 6.73 GB | 7.82 GB | 23 % | 0 | 1705 | 40.8 |

The same renders under the build that corrected the budget by the process's footprint, in the table above, took 27.7 and 21.0 s and had a real total of 4.54 and 6.18 GB, and another render at 4 GB under that build took 23.5 s. Under the build before the correction they took 76.0 and 37.7 s, with a real total of 5.20 and 7.02 GB and 46 and 35 % free at the lowest.

### Renders of 16 videos with a turn's frames before an open reader

Supports: the rule that a turn's frames come before another video's open reader in [The budget](../spec/FRAMES-30/SPEC.md#the-budget) and [FRAMES-21](../spec/FRAMES-21/SPEC.md#rules), and the alternative of keeping open readers first in [FRAMES-21](../spec/FRAMES-21/SPEC.md#alternatives-considered).

On: the reference machine with the programs of a working day open, `render` built for release at commit afba2b4e, whose decoder admits a turn with room for the frames it keeps and closes readers of other videos for it, the render of 16 videos of the ladder above, 180 frames of each, at 4 GB and at the default, 6 GB, twice each, sampled as in the ladder.

Numbers:

| Limit | Run | Seconds | Readers opened again | Frames decoded | Budget's `turns` peak | Readers closed | Real total | Lowest free | Swapped out |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 4 GB | 1 | 18.8 | 338 | 2880 | 1.64 GB | 317 | 4.74 GB | 42 % | 0 |
| 4 GB | 2 | 17.6 | 330 | 2880 | 1.62 GB | 320 | 4.91 GB | 54 % | 0 |
| 6 GB | 1 | 13.7 | 68 | 2880 | 0.32 GB | 25 | 6.69 GB | 37 % | 0 |
| 6 GB | 2 | 13.7 | 68 | 2880 | 0.32 GB | 25 | 6.74 GB | 37 % | 0 |

Every frame read was decoded once. At 4 GB each video opened a reader again about 21 times, about once for each turn of 8 of its 180 frames, and at 6 GB, which holds readers for 15 of the 16 videos, the readers were opened again 68 times in all. Under the build that kept open readers first, at commit 691fe2fd with macOS 27.2, the same renders of videos of 1206 by 2622 pixels opened a reader again 1536 and 1326 times and decoded 4112 and 3598 frames for the 2880 they read, their `turns` peaked at 0.40 and 0.26 GB, and they took 48.4 and 40.8 s.

### A decoded frame read through a texture cache

Supports: [Pictures](../spec/FRAMES-21/SPEC.md#pictures), the decoder reading a decoded frame through textures made on its own surface, and the alternative of a Core Video texture cache in [Alternatives considered](../spec/FRAMES-30/SPEC.md#alternatives-considered).

On: the reference machine with macOS 27.2, a render as the ladder's above of 8 ProRes 4444 videos of 1206 by 2622 pixels at a limit of 2 GB, with the decoder reading each decoded frame through a Core Video texture cache.

Numbers: the decoding service held 7.0 GB while the budget counted 1.98 GB.

### Frame blending

Supports: [Notes](../spec/FRAMES-31/SPEC.md#notes), on what a clip with `frameBlending` costs.

On: the reference machine, quiet, `render` built for release at commit f4f6eeb0, one storyline clip of a 1920 by 1080 ProRes 422 video of 180 frames at 30 fps in a 1920 by 1080 sequence at 30 fps written as ProRes 422 HQ, at speed 0.5 (90 media frames over 180 output frames), 1, 2.5 (72 output frames) and reversed at half speed by `timeRemap`, without the key and with it, one render of each.

Numbers:

| Renderer | Clip | Key | Seconds | Draw seconds | Decode seconds | Pictures given | Frames decoded | Readers opened again | Budget's `pictures` peak |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `quartz` | speed 0.5 | off | 1.96 | 1.24 | 0.09 | 90 | 90 | 0 | 0.03 GB |
| `quartz` | speed 0.5 | on | 2.98 | 2.52 | 0.09 | 91 | 91 | 0 | 0.06 GB |
| `quartz` | speed 1 | off | 1.84 | 1.37 | 0.10 | 180 | 180 | 0 | 0.03 GB |
| `quartz` | speed 1 | on | 1.71 | 1.26 | 0.10 | 180 | 180 | 0 | 0.03 GB |
| `quartz` | speed 2.5 | off | 0.94 | 0.51 | 0.08 | 72 | 178 | 0 | 0.03 GB |
| `quartz` | speed 2.5 | on | 1.18 | 0.69 | 0.09 | 108 | 179 | 0 | 0.06 GB |
| `quartz` | reversed | off | 3.02 | 1.29 | 1.63 | 91 | 91 | 90 | 0.03 GB |
| `quartz` | reversed | on | 3.44 | 1.71 | 1.62 | 91 | 91 | 90 | 0.06 GB |
| `metal` | speed 0.5 | off | 0.81 | 0.26 | 0.08 | 90 | 90 | 0 | 0.03 GB |
| `metal` | speed 0.5 | on | 0.84 | 0.32 | 0.08 | 91 | 91 | 0 | 0.06 GB |
| `metal` | speed 1 | off | 0.86 | 0.26 | 0.09 | 180 | 180 | 0 | 0.03 GB |
| `metal` | speed 1 | on | 0.88 | 0.27 | 0.09 | 180 | 180 | 0 | 0.03 GB |
| `metal` | speed 2.5 | off | 0.63 | 0.13 | 0.09 | 72 | 178 | 0 | 0.03 GB |
| `metal` | speed 2.5 | on | 0.77 | 0.18 | 0.09 | 108 | 179 | 0 | 0.06 GB |
| `metal` | reversed | off | 1.91 | 0.28 | 1.13 | 91 | 91 | 90 | 0.03 GB |
| `metal` | reversed | on | 1.95 | 0.31 | 1.16 | 91 | 91 | 90 | 0.06 GB |

At speed 1 of media at the sequence's rate every weight is 0, so the key adds nothing. A reversed clip opens a reader again for each frame with or without the key.

## The pack tracking

### The `planar` tracker losing a target

Supports: [The trackers](../packs/tracking/tools/track/README.md#the-trackers), on when the `planar` tracker reports its target lost.

On: 640 by 360 H.264 video of a textured poster in perspective with a bar growing over the target from its left or its top edge, and a target of one flat grey.

Numbers: under the bar from the left the poster was tracked to 30 % covered and lost at 32 %, and under the bar from the top tracked to 32 % and lost at 34 %. Every frame tracked was within 0.3 pixels. The flat grey target was lost on the first frame after its own.

### The reach of the `planar` tracker

Supports: [The trackers](../packs/tracking/tools/track/README.md#the-trackers), on how far the `planar` tracker finds a target that moved between two frames, how far the `point` tracker does, and the confidence of the frames each takes off the target.

On: the reference machine with macOS 27.2, `tracking/track` built for release at commit b16dbf73, 1080 by 1920 H.264 videos at 30 fps rendered by frames from image sequences, each frame a still of 1080 by 3980 pixels moved upward by whole pixels: a list of rows 130 pixels apart, each an icon, a bold title line and a grey subtitle line, and a picture of shapes and words of random sizes, greys and places that repeats nothing. The targets were areas of 513 by 46 (a title line), 1040 by 130 (one row) and 1040 by 400 (three rows), the same areas on both pictures. The first frame was measured on pairs of frames, the second moved by d from the first, tracked from the first with `--to` the second, for d from 2 to 200. A change of speed was measured on runs at rest on their first frame and then moving with an acceleration a, so each frame moved a more than the one before, tracked over 4 to 9 frames. A steady speed was measured on runs that reached 40, 80 and 120 pixels a frame at an acceleration of 8 and kept it for 20, 10 and 3 frames, the targets 650 pixels lower so they stayed in the picture. A frame counted as tracked where the centroid was within 1 pixel of where it was drawn, whatever its confidence, and each frame's confidence was read from `--print report` against the least of 0.91. The stills and the runs are those of `source/tracking/measurement/measure.py`.

Numbers: the largest d and a with every smaller one tracked, in pixels.

| Picture | Target | `planar` first frame | `planar` change of speed | `point` first frame | `point` change of speed |
| --- | --- | --- | --- | --- | --- |
| list | line 46 | 132 | 80 or more | 60 and 64 | 60 and 64 |
| list | row 130 | 146 | 80 or more | 64 | 64 |
| list | block 400 | 152 | 80 or more | 64 | 64 |
| no repeats | strip 46 | 142 | 80 or more | 72 | 72 |
| no repeats | strip 130 | 148 | 80 or more | 96 | 80 or more |
| no repeats | strip 400 | 164 | 80 or more | 122 | 80 or more |

Every frame tracked was at the least confidence or above, but for the 46 pixel strip on moves of 138 to 142, below it. Every steady speed was tracked to the run's end by both trackers on every target. Past the distances of the table `planar` lost the target on the picture that repeats nothing, but for the 400 pixel strip on moves of 174, 196 and 198, which it found. On the list it took the line and the row one row, 130 pixels, off, and the block two rows off, but on moves of 158 to 164, 192 and 196, where it found the block itself. Every frame taken off was below the least, from 0.894 for the line down. `point` lost the target past its distances, but for the block of the list, which it took one row off on every move from 66 to 194, each below the least, and lost from 196. On the list and the picture that repeats nothing, the frames `planar` tracked held 0.988 or more, but for the 46 pixel strip on the moves past 136, and those `point` tracked 0.934 or more. The least of 0.91 lies between the highest frame taken off, 0.894, and the lowest tracked but for the strip past 136, 0.934.

With the build of commit 742f99bd, a 1920 by 1080 H.264 video of the picture that repeats nothing, scrolled up 4 pixels a frame over 108 frames, with a target of 640 by 200 tracked over every frame, took 3.9 seconds with `planar`, 2.8 seconds with `planar` built before its search (commit 3c33b872), and 5.5 seconds with `point`, each the median of three runs.

### The `planar` tracker on rows drawn the same

Supports: [The trackers](../packs/tracking/tools/track/README.md#the-trackers), on the confidence the `planar` tracker gives rows that look the same, which it tells apart by the prediction.

On: the runs, targets, machine and build of the reach above, on a third picture, the list with every row drawn as its first, an icon of one grey, "Order 3 shipped to Seoul" and "Arrives in 1 days, tracking 100000", and for the last two rows with `planar` built at commit c4fd0c74, before the prediction told the rows apart. A run held still over 10 frames was measured besides. A frame counted as tracked where the centroid was within 1 pixel of where it was drawn, whatever its confidence, against the least of 0.91.

Numbers: the largest d and a with every smaller one tracked, in pixels, where the frames tracked fell below the least, and how the runs past them ended.

| Target | Still | First frame | Change of speed | Steady speeds | Past them |
| --- | --- | --- | --- | --- | --- |
| line 46 | tracked | 64, below the least from 6 | 64, below the least from 6 | 40, 80 and 120, below the least | on the first frame one row off, below the least from 66 to 124 and from 136, at 0.91 or more from 126 to 134; on a change of speed off by 6 to 10 rows, below the least |
| row 130 | tracked | 64, below the least from 6 | 60, below the least from 6 | 40, 80 and 120, below the least | on the first frame as the line; on a change of speed off by 2 to 10 rows, below the least |
| block 400 | tracked | 32, below the least from 12 | 34, below the least from 12 | 120 | on the first frame the block itself or one row off up to 96, one or two rows off from 98 on, below the least from 98 to 118 and 142 to 162 and at 0.91 or more on the others; on a change of speed tracked below the least on 8 runs, off below the least on 6 and off at 0.91 or more on 9; at 40 and 80 a frame nine or ten rows off at 0.91 or more |
| line 46 and row 130 at commit c4fd0c74 | lost | none | none | none | lost on the first frame after their own |
| block 400 at commit c4fd0c74 | tracked | 40 | 12 | 40 and 80 | one row off or more on most moves |

A row taken where it moved less than half the rows' spacing, 65 pixels, from the prediction holds 1 − 2d / 130 and every frame after holds no more, so a move from rest is below the least from 6 pixels and a row taken off it the frame before is too. A move within 4 pixels of 130 puts the row above where the prediction puts the target, so it is taken one row off at 0.91 or more: the picture and the prediction both say it did not move. The block of three rows, 400 pixels high, holds its own picture one row, 130 pixels, up or down, closer than half its short side, so its rows count as one place, taken by their share, which is 1 on a row off as on the block itself. Which of them it takes differs between two renders of the same stills: on another render it tracked the block over the steady speeds of 40, 80 and 120 to the runs' end.

### The confidence on a screen recording

Supports: [The trackers](../packs/tracking/tools/track/README.md#the-trackers), on the confidence of the frames each tracker tracks on a recording of a screen, as recorded and made smaller.

On: the reference machine with macOS 27.2, `tracking/track` built for release at commit b16dbf73, and for the row "before" at commit 84806373. A Simulator recording of an iPhone 17 Pro with iOS 27.2, 1206 by 2622, H.264 written by `xcrun simctl io recordVideo --codec=h264`, about 58 frames a second at varying times, 6.0 Mbit/s with a keyframe every 0.48 seconds, of a web page in Safari that scrolls a list of rows 130 pixels apart, each an icon, a bold title and a grey subtitle, by whole pixels: held still, speeding up to 300 pixels a second, steady, up to 1200, steady, slowing to rest, still, a jump of one row, up to 2400, steady, slowing to rest, still. The page draws each frame's scroll offset as a barcode beside the list, which gives where each target lies. The same recording made smaller by `frames transcode --codec h264` with `--quality medium` (1.4 Mbit/s) and `--quality low` (0.9 Mbit/s), each at 60 frames a second with a keyframe every 0.55 seconds. Each of the 11 parts of the scroll of the list was tracked from its first frame to its last with two targets, a row of 1080 by 130 and its title line, 420 by 52, the row with `planar` alone, since the features of `point` on it reach the barcode. A frame counted as tracked where the centroid was within 3 pixels of where it lies, and its confidence was read from `--print report`. The page and the runs are those of `source/tracking/measurement/recording.html` and `measure.py recording`.

Numbers: the frames tracked of the frames asked, the lowest confidence of a frame tracked and the frames tracked below 0.91. No frame was taken off the target.

| Recording | Tracker | Tracked | Lowest | Below 0.91 |
| --- | --- | --- | --- | --- |
| as recorded | `planar` | 1208 of 1208 | 0.998 | 0 |
| as recorded | `planar` before | 1208 of 1208 | 0.991 | 0 |
| as recorded | `point` | 544 of 604 | 1.000 | 0 |
| medium | `planar` | 1074 of 1074 | 0.939 | 0 |
| medium | `planar` before | 1074 of 1074 | 0.757 | 355 |
| medium | `point` | 484 of 537 | 0.994 | 0 |
| low | `planar` | 1074 of 1074 | 0.765 | 574 |
| low | `planar` before | 736 of 1074 | 0.667 | 446 |
| low | `point` | 484 of 537 | 0.968 | 0 |

`point` lost the title line at the jump of one row, 130 pixels between two frames, past its reach. The compression of a smaller video moves the edges of drawn text by a fraction of a pixel, which `planar` before took for detail that did not match, so it read frames tracked where the target lies below the least and lost them on the low recording. On the low recording the compression takes off as much of the text's detail as a row one row off lacks of the row on the list of the reach above, so the frames tracked there read below the least.
