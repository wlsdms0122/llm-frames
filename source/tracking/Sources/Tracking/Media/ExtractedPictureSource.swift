//
//  ExtractedPictureSource.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

import ToolSupport

// The analysis pictures of a medium's frames, read from the picture stream frames' `extract - --step frame` writes
// (FRAMES-23 The picture stream), so no picture is written to disk. A walk forwards is one stream from its first
// frame to its last, read a few pictures ahead of the tracker and closed where the tracker stops. The stream runs
// forward only, so a walk backwards reads ranges, each a stream of its own read whole and given in reverse.
struct ExtractedPictureSource: PictureSource, Sendable {
    // MARK: - Property
    // A range backwards is one run of `extract`, which costs a start and then each frame's picture, and its frames are
    // all read before the tracker sees the first. Ranges that start short and double keep the frames read past a
    // target lost early under the frames tracked. A walk backwards holds the grey pictures of two ranges at most, 32
    // of them, each 4 bytes a pixel, about 265 MB at 1920 by 1080.
    static let firstBackwardRangeLength = 8
    static let largestBackwardRangeLength = 16
    // The pictures a walk forwards holds unread.
    static let forwardReadAheadLength = 2

    let frameTimes: [Double]

    private let runner: FramesRunner
    private let media: MediaArgument
    private let colorSpace: String?

    // MARK: - Initializer
    init(
        runner: FramesRunner,
        media: MediaArgument,
        frameTimes: [Double],
        colorSpace: String?
    ) {
        self.runner = runner
        self.media = media
        self.frameTimes = frameTimes
        self.colorSpace = colorSpace
    }

    // MARK: - Public
    func pictures(atFrames indices: [Int]) throws -> any PictureWalk {
        guard let first = indices.first, let last = indices.last else {
            preconditionFailure("a walk starts at a frame")
        }
        guard last < first else {
            return PictureReadAhead(
                walk: try stream(first...last),
                count: last - first + 1,
                capacity: Self.forwardReadAheadLength
            )
        }

        return BackwardPictureWalk(
            first: first,
            last: last,
            firstRangeLength: Self.firstBackwardRangeLength,
            largestRangeLength: Self.largestBackwardRangeLength
        ) { range in
            try stream(range)
        }
    }

    // MARK: - Private
    // The stream of the frames from index `frames.lowerBound` to `frames.upperBound`, started. The range given to
    // `extract` runs from halfway between the first frame and the one before to halfway between the last and the one
    // after, so a frame time rounded to the microsecond never falls on its edge.
    private func stream(_ frames: ClosedRange<Int>) throws -> FramePictureStream {
        let writer = JSONWriter()
        let from = frames.lowerBound == 0 ? 0 : (frameTimes[frames.lowerBound - 1] + frameTimes[frames.lowerBound]) / 2
        var arguments = [media.path, "-"] + media.rateOptions + ["--step", "frame", "--from", writer.number(from)]
        if frames.upperBound + 1 < frameTimes.count {
            let to = (frameTimes[frames.upperBound] + frameTimes[frames.upperBound + 1]) / 2
            arguments += ["--to", writer.number(to)]
        }
        if let colorSpace {
            arguments += ["--color-space", colorSpace]
        }

        return FramePictureStream(process: try runner.start("extract", arguments), times: frames.map { frameTimes[$0] })
    }
}
