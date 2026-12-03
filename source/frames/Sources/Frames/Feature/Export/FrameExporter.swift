//
//  FrameExporter.swift
//  Frames
//
//  Created by JSilver on 11/17/26.
//

import Foundation

// Takes frames out of a medium, an image sequence or a resolved document without encoding a video. `still` draws
// sequence frames side by side at full size, `sheet` lays the frames of a video, an image sequence or a document out
// on a grid, and `extract` writes each frame of any of them, or the one picture of a still or a page, to a PNG of its
// own, named by its index, or to a stream of pictures. Everything that can refuse does before the first file or
// picture is written, in this order: the output, the times, every pinned file's hash and the decoder on every pinned
// media (for a medium, the decoder on it), the renderer on every list it draws, a sheet's own among them, and the run's
// memory limit against the run's floor, which those checks and the output frames the command holds give (FRAMES-30
// The budget). Every picture is an analysis picture (FRAMES-26), 8-bit sRGB whatever the sequence's colour space, and
// a label lies on the analysis picture of its frame.
package struct FrameExporter: Sendable {
    // MARK: - Property
    // The longest side of a sheet's cell, so a sheet of many frames stays a picture one can open and read.
    private static let cellSide = 480.0

    private let decoder: any MediaDecoder
    private let renderer: any Renderer
    private let encoder: any Encoder
    private let mediaFacts: any MediaFactProvider
    private let hasher: any FileHashProvider
    private let budget: MemoryBudget
    private let pinned: PinnedReferenceChecker
    private let composer: ContactSheetComposer
    private let evaluator = Evaluator()

    // MARK: - Initializer
    // `shaper` sets the time labels of `still` and `sheet`, and `budget` is the run's.
    package init(
        decoder: any MediaDecoder,
        renderer: any Renderer,
        encoder: any Encoder,
        mediaFacts: any MediaFactProvider,
        shaper: any ShapingProvider,
        budget: MemoryBudget
    ) {
        self.init(
            decoder: decoder,
            renderer: renderer,
            encoder: encoder,
            mediaFacts: mediaFacts,
            shaper: shaper,
            budget: budget,
            hasher: FileHasher()
        )
    }

    init(
        decoder: any MediaDecoder,
        renderer: any Renderer,
        encoder: any Encoder,
        mediaFacts: any MediaFactProvider,
        shaper: any ShapingProvider,
        budget: MemoryBudget,
        hasher: any FileHashProvider
    ) {
        self.decoder = decoder
        self.renderer = renderer
        self.encoder = encoder
        self.mediaFacts = mediaFacts
        self.budget = budget
        self.hasher = hasher
        self.pinned = PinnedReferenceChecker(decoder: decoder, hasher: hasher)
        self.composer = ContactSheetComposer(shaper: shaper, hasher: hasher)
    }

    // MARK: - Public
    // The sequence frames at `times`, in the order given, on one row at the sequence's size, labelled in `labelFace`.
    package func still(
        _ sequence: ResolvedSequence,
        at times: [Double],
        labelFace: FontFace,
        to output: String
    ) throws {
        try checkOutput(output)
        guard !times.isEmpty else { throw ExportError.noTime }

        let span = FrameSpan(end: sequence.format.duration, kind: "sequence")
        for time in times {
            try span.check(time, option: "--at")
        }

        let frames = try frames(of: sequence, at: times)
        try draw(
            frames,
            in: sequence.format.output,
            size: frames.size,
            columns: times.count,
            labelFace: labelFace,
            to: output
        )
    }

    // The frames over `range` on a grid of `columns`, each scaled so its longer side is at most 480 pixels, never
    // enlarged, labelled in `labelFace`.
    package func sheet(
        _ source: FrameSource,
        range: FrameRange,
        columns: Int,
        labelFace: FontFace,
        to output: String
    ) throws {
        try checkOutput(output)
        guard columns > 0 else { throw ExportError.nonPositiveColumns(columns) }

        let frames = try frames(of: source, range: range)
        let size = frames.size
        let scale = min(Self.cellSide / max(size.width, size.height), 1)
        let cell = Size(
            width: max((size.width * scale).rounded(), 1),
            height: max((size.height * scale).rounded(), 1)
        )
        try draw(frames, in: self.output(of: source), size: cell, columns: columns, labelFace: labelFace, to: output)
    }

    // The frames `range` gives at full size and without labels, as `0000.png`, `0001.png` and on in time order in
    // `directory`, which is made when it is missing. A medium is read in `colorSpace` where one is named, which a
    // document refuses, since its clips write their own. Gives each file written, in that order, with the time of the
    // frame it shows, and the scale of the pictures' pixels per media pixel.
    package func extract(
        _ source: FrameSource,
        range: ExtractRange,
        colorSpace: ColorSpace? = nil,
        to directory: String
    ) throws -> ExtractReport {
        let (sampled, scale) = try checkedFrames(of: source, range: range, colorSpace: colorSpace)

        do {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        } catch {
            throw ExportError.unwritableDirectory(path: directory)
        }

        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        let output = output(of: source)
        var written: [ExtractedFrame] = []
        try forEachBitmap(of: sampled) { index, time, bitmap in
            let path = folder.appendingPathComponent(String(format: "%04d.png", index)).path
            try encoder.writeAnalysisPicture(of: bitmap, in: output, to: path)
            written.append(ExtractedFrame(time: time, file: path))

            return true
        }

        return ExtractReport(scale: scale, frames: written)
    }

    // The frames `extract` writes to a directory, the same frames in the same order, to `stream` instead, each picture
    // with the time of its frame and the scale of its pixels. It ends after the last frame, or at once, without an
    // error, where the stream's reader has closed it, reading and drawing no frame after.
    package func extract(
        _ source: FrameSource,
        range: ExtractRange,
        colorSpace: ColorSpace? = nil,
        to stream: PictureStream
    ) throws {
        let (sampled, scale) = try checkedFrames(of: source, range: range, colorSpace: colorSpace)

        let output = output(of: source)
        try forEachBitmap(of: sampled) { _, time, bitmap in
            try stream.write(encoder.analysisPixels(of: bitmap, in: output), time: time, scale: scale)
        }
    }

    // MARK: - Private
    // The frames `extract` writes of `source` over `range`, once the renderer has checked every list among them and
    // the run's memory limit is checked against its floor, with one frame being written (FRAMES-30 The budget).
    private func checkedFrames(
        of source: FrameSource,
        range: ExtractRange,
        colorSpace: ColorSpace?
    ) throws -> (frames: SampledFrames, scale: Double) {
        let (sampled, scale) = try extractedFrames(of: source, range: range, colorSpace: colorSpace)
        for frame in sampled.frames {
            guard case let .displayList(list) = frame.picture else { continue }

            try renderer.check(list, ofFrameAt: frame.time)
        }
        budget.require(frameBytes(of: source, size: sampled.size), for: .frames)
        try budget.checkFloor()

        return (sampled, scale)
    }

    // Hands `body` each frame's index, time and picture in time order, one at a time, each read or drawn once the one
    // before it is handed and let go of after, until `body` gives false.
    private func forEachBitmap(
        of sampled: SampledFrames,
        _ body: (Int, Double, Bitmap) throws -> Bool
    ) throws {
        for (index, frame) in sampled.frames.enumerated() {
            let upcoming = sampled.frames.dropFirst(index + 1).prefix(decoder.framesAhead).map(\.picture)
            guard try body(index, frame.time, try bitmap(of: frame.picture, upcoming: upcoming)) else { return }
        }
    }

    // A sequence frame of a colour space other than `srgb`, and one given as samples, is first drawn and written as its
    // analysis picture to a folder of its own, removed after, and drawn on the sheet from there, so its label lies on
    // the analysis picture and a frame with motion blur shows the mean of its samples (FRAMES-29), since a nested list
    // holds none. Any other frame's list is nested in the sheet: an `srgb` frame's analysis picture is its working
    // values clipped, which the sheet's output clips. A video's frame is read as its analysis picture.
    private func draw(
        _ frames: SampledFrames,
        in sequenceOutput: ColorConversion,
        size: Size,
        columns: Int,
        labelFace: FontFace,
        to output: String
    ) throws {
        let isDrawn = { (list: DisplayList) in
            switch list.content {
            case .items: sequenceOutput.space != .srgb
            case .samples: true
            }
        }
        let drawn = frames.frames.compactMap { frame -> (time: Double, list: DisplayList)? in
            guard case let .displayList(list) = frame.picture, isDrawn(list) else { return nil }

            return (frame.time, list)
        }
        for frame in drawn {
            try renderer.check(frame.list, ofFrameAt: frame.time)
        }
        // The sheet is checked as it is laid out before a cell is read, a cell of a frame drawn first standing as an
        // empty list of the frames' size. Drawn, that cell shows the frame's analysis picture of the frames' size at 4
        // bytes a pixel, a file of its own, so the budget is given twice those pictures and those the other cells read,
        // the floor the renderer's check of the drawn sheet gives.
        let laidOut = frames.frames.map { frame in
            guard case let .displayList(list) = frame.picture, isDrawn(list) else { return ContactSheetCell(frame) }

            let empty = DisplayList(size: frames.size, background: list.background, seed: list.seed, items: [])
            return ContactSheetCell(SampledFrame(time: frame.time, picture: .displayList(empty)))
        }
        let layout = try composer.sheet(of: laidOut, size: size, columns: columns, face: labelFace)
        try renderer.check(layout)
        let drawnBytes = drawn.count * Int(frames.size.width) * Int(frames.size.height) * 4
        budget.require(2 * (try renderer.pictureBytes(of: layout) + drawnBytes), for: .pictures)
        // The output frames are the sheet's own and each frame drawn first, of the frames' size, one at a time, each
        // let go of once its analysis picture is written and all before the sheet is drawn.
        let drawnFrameBytes = drawn.isEmpty ? 0 : Self.workingBytes(of: frames.size)
        budget.require(max(Self.workingBytes(of: layout.size), drawnFrameBytes), for: .frames)
        try budget.checkFloor()

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        if !drawn.isEmpty {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let cells = try frames.frames.enumerated().map { index, frame in
            guard case let .displayList(list) = frame.picture, isDrawn(list) else { return ContactSheetCell(frame) }

            let path = folder.appendingPathComponent("\(index).png").path
            try encoder.writeAnalysisPicture(of: renderer.frame(of: list).bitmap, in: sequenceOutput, to: path)
            let media = PinnedMedia(source: .file(try PinnedFile(path: path, hashes: hasher), frameTimes: nil))

            let picture = MediaFrame(media: media, index: 0, play: .file, reading: .analysis(colorSpace: nil))
            return ContactSheetCell(SampledFrame(time: frame.time, picture: .media(picture)))
        }
        let sheet = try composer.sheet(
            of: cells,
            size: size,
            columns: columns,
            face: labelFace
        )
        try renderer.check(sheet)

        try encoder.writeAnalysisPicture(of: try renderer.frame(of: sheet).bitmap, in: ColorConversion(space: .srgb), to: output)
    }

    private func frames(
        of source: FrameSource,
        range: FrameRange
    ) throws -> SampledFrames {
        switch source {
        case let .medium(path, _):
            return try frames(ofVideo: path, range: range)

        case let .imageSequence(directory, fps):
            guard let probed = try mediaFacts.probedImageSequence(at: directory) else {
                throw ExportError.missingMedia(path: directory)
            }
            let sequence = ImageSequence(probed: probed, directory: directory, fps: fps)

            return try frames(
                of: sequence.file,
                size: probed.size,
                times: try range.times(end: sequence.duration, kind: "image sequence")
            )

        case let .document(sequence):
            let times = try range.times(end: sequence.format.duration, kind: "sequence")

            return try frames(of: sequence, at: times)
        }
    }

    // Composite frames at sequence times, as `render` draws them, once the files the sequence pins are checked.
    private func frames(
        of sequence: ResolvedSequence,
        at times: [Double]
    ) throws -> SampledFrames {
        try pinned.check(sequence.pinnedReferences)

        return SampledFrames(
            size: sequence.format.size,
            frames: times.map { time in
                SampledFrame(time: time, picture: .displayList(evaluator.displayList(of: sequence, at: time)))
            }
        )
    }

    // The frames of a video file at media times.
    private func frames(
        ofVideo path: String,
        range: FrameRange
    ) throws -> SampledFrames {
        guard let medium = try mediaFacts.probedMedium(of: path) else { throw ExportError.missingMedia(path: path) }
        guard case let .media(.video(video)) = medium else {
            throw ExportError.notVideo(path: path, kind: medium.kind)
        }

        let times = try range.times(end: video.duration, kind: "video")
        let file = MediaFile(path: path, probed: .video(video))

        return try frames(of: file, size: video.size, times: times)
    }

    // The frames of a video or an image sequence shown at media times, as a storyline clip shows them, each read as an
    // analysis picture, once the decoder has checked it reads the file's pictures so.
    private func frames(
        of file: MediaFile,
        size: Size,
        times: [Double]
    ) throws -> SampledFrames {
        try decoder.check(file, reading: .analysis(colorSpace: nil))

        let media = try PinnedMedia(file: file, hashes: hasher)
        return SampledFrames(
            size: size,
            frames: times.map { time in
                SampledFrame(
                    time: time,
                    picture: .media(MediaFrame(
                        media: media,
                        mediaTime: time,
                        play: .file,
                        reading: .analysis(colorSpace: nil)
                    ))
                )
            }
        )
    }

    // The frames `extract` writes of `source` over `range`, each under the time of the frame it shows, with the scale
    // of their pixels per media pixel: a document's at sequence times, at the scale 1 of the sequence's pixels.
    private func extractedFrames(
        of source: FrameSource,
        range: ExtractRange,
        colorSpace: ColorSpace?
    ) throws -> (frames: SampledFrames, scale: Double) {
        switch source {
        case let .medium(path, page):
            return try extractedFrames(ofMedium: path, page: page, range: range, colorSpace: colorSpace)

        case let .imageSequence(directory, fps):
            guard let probed = try mediaFacts.probedImageSequence(at: directory) else {
                throw ExportError.missingMedia(path: directory)
            }
            let sequence = ImageSequence(probed: probed, directory: directory, fps: fps)
            let frames = try extractedFrames(
                of: sequence.file,
                size: probed.size,
                range: range,
                span: FrameSpan(end: sequence.duration, kind: "image sequence"),
                colorSpace: colorSpace
            )

            return (frames, 1)

        case let .document(sequence):
            guard colorSpace == nil else { throw ExportError.colorSpaceOfDocument }

            let format = sequence.format
            let span = FrameSpan(end: format.duration, kind: "sequence")
            let (from, to, step) = range.bounds
            let times = switch step {
            case let .seconds(seconds):
                try FrameRange(from: from, to: to, step: seconds).times(end: span.end, kind: span.kind)

            case .frame:
                try frameIndices(among: (0..<format.frameCount).map(format.frameTime), from: from, to: to, span: span)
                    .map(format.frameTime)
            }

            return (try frames(of: sequence, at: times), 1)
        }
    }

    // The frames `extract` writes of a media file: a page of a PDF, `page` or the one page of a PDF of one page, as its
    // analysis picture, the whole page at the scale the decoder draws it at, over white; a still's one picture at its
    // own pixels; and a video's frames over `range`. A still and a page take no range, and sound has no picture.
    private func extractedFrames(
        ofMedium path: String,
        page: Int?,
        range: ExtractRange,
        colorSpace: ColorSpace?
    ) throws -> (frames: SampledFrames, scale: Double) {
        let reading = PictureReading.analysis(colorSpace: colorSpace)
        switch try mediaFacts.commandPage(page, of: path) {
        case let .page(number):
            guard let probed = try mediaFacts.probedPage(number, of: path) else {
                throw ExportError.missingMedia(path: path)
            }
            guard range == .whole else { throw ExportError.rangeOfStill(path: path, kind: .page) }
            let file = MediaFile(path: path, kind: .page(number, size: probed.size))
            if let refused = file.pageRefusedColorSpace(colorSpace) {
                throw AnalysisError.highDynamicRangePage(file: path, page: number, colorSpace: refused)
            }
            let (region, scale) = decoder.analysisRegion(ofPageSize: probed.size)
            let size = Size(width: Double(region.width), height: Double(region.height))

            return (try pictures(of: file, size: size, frames: [(0, 0)], reading: reading), scale)

        case let .unnamed(pageCount):
            throw AnalysisError.unnamedPage(file: path, pageCount: pageCount)

        case let .media(probed):
            guard let size = probed.size else { throw ExportError.noPicture(path: path) }

            let file = MediaFile(path: path, probed: probed)
            guard !probed.kind.isStill else {
                guard range == .whole else { throw ExportError.rangeOfStill(path: path, kind: probed.kind) }

                return (try pictures(of: file, size: size, frames: [(0, 0)], reading: reading), 1)
            }
            let frames = try extractedFrames(
                of: file,
                size: size,
                range: range,
                span: FrameSpan(end: probed.duration, kind: "video"),
                colorSpace: colorSpace
            )

            return (frames, 1)

        case nil:
            throw ExportError.missingMedia(path: path)
        }
    }

    // The frames of a video or an image sequence over `range`, `span` its media time: with a step in seconds the frame
    // shown at each time, and with `--step frame` every frame whose own media time lies in the range, each under the
    // media time of its frame.
    private func extractedFrames(
        of file: MediaFile,
        size: Size,
        range: ExtractRange,
        span: FrameSpan,
        colorSpace: ColorSpace?
    ) throws -> SampledFrames {
        let (from, to, step) = range.bounds
        let frames: [(index: Int, time: Double)] = switch step {
        case let .seconds(seconds):
            try FrameRange(from: from, to: to, step: seconds).times(end: span.end, kind: span.kind).map { time in
                (file.frameIndex(at: time), file.frameTime(at: time) ?? time)
            }

        case .frame:
            try frameIndices(among: file.frameTimes, from: from, to: to, span: span).map { index in
                (index, file.frameTimes[index])
            }
        }

        return try pictures(of: file, size: size, frames: frames, reading: .analysis(colorSpace: colorSpace))
    }

    // The indices of the times among `frameTimes` that lie in [from, to), measured to the microsecond, once `from` and
    // `to` are checked against `span`, `to` its end where it is not given: the frames `--step frame` writes.
    private func frameIndices(
        among frameTimes: [Double],
        from: Double?,
        to: Double?,
        span: FrameSpan
    ) throws -> [Int] {
        let range = FrameRange(from: from, to: to)
        let last = try range.checkedLast(end: span.end, kind: span.kind)

        return frameTimes.indices.filter { index in
            let ticks = frameTimes[index].timeTicks
            return range.start.timeTicks <= ticks && ticks < last.timeTicks
        }
    }

    // The frames of `file` by their indices, each under its time, every one `size` pixels and read as `reading` says,
    // once the decoder has checked it reads the file's pictures so.
    private func pictures(
        of file: MediaFile,
        size: Size,
        frames: [(index: Int, time: Double)],
        reading: PictureReading
    ) throws -> SampledFrames {
        try decoder.check(file, reading: reading)

        let media = try PinnedMedia(file: file, hashes: hasher)
        return SampledFrames(
            size: size,
            frames: frames.map { frame in
                SampledFrame(
                    time: frame.time,
                    picture: .media(MediaFrame(media: media, index: frame.index, play: .file, reading: reading))
                )
            }
        )
    }

    // A media frame as the decoder reads it, an analysis picture not resampled, and a display list as the renderer
    // draws it. `upcoming` is the pictures read after it, in order, as many as the decoder's `framesAhead` where that
    // many follow: once a media frame is read the decoder is told the media frame after it, and the renderer draws a
    // list knowing the lists after it.
    private func bitmap(
        of picture: SampledPicture,
        upcoming: [SampledPicture]
    ) throws -> Bitmap {
        switch picture {
        case let .media(frame):
            let bitmap = try decoder.picture(of: frame).bitmap
            if case let .media(next)? = upcoming.first { decoder.readAhead(of: [next]) }

            return bitmap

        case let .displayList(list):
            let lists = upcoming.compactMap { picture -> DisplayList? in
                guard case let .displayList(list) = picture else { return nil }

                return list
            }

            return try renderer.frame(of: list, upcoming: lists).bitmap
        }
    }

    // The bytes of the frame `extract` writes: a document's frame as the renderer draws it, and a medium's or an image
    // sequence's as its analysis picture, at 4 bytes a pixel.
    private func frameBytes(
        of source: FrameSource,
        size: Size
    ) -> Int {
        switch source {
        case .medium, .imageSequence:
            Int(size.width.rounded(.up)) * Int(size.height.rounded(.up)) * 4

        case .document:
            Self.workingBytes(of: size)
        }
    }

    // The bytes of a frame of `size` as a renderer draws it, working values in RGBA half floats.
    private static func workingBytes(of size: Size) -> Int {
        Int(size.width.rounded(.up)) * Int(size.height.rounded(.up)) * 4 * MemoryLayout<UInt16>.size
    }

    // The output a source's frames are written by: a sequence's, and `srgb` for a medium's or an image sequence's,
    // which the decoder reads as analysis pictures.
    private func output(of source: FrameSource) -> ColorConversion {
        switch source {
        case .medium, .imageSequence:
            ColorConversion(space: .srgb)

        case let .document(sequence):
            sequence.format.output
        }
    }

    private func checkOutput(_ output: String) throws {
        guard URL(fileURLWithPath: output).pathExtension.lowercased() == "png" else {
            throw ExportError.outputExtension(path: output)
        }
    }
}
