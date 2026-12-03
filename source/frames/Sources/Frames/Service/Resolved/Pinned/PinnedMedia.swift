//
//  PinnedMedia.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// Media as the resolved document pins it: its files, and the media time of each frame of a video or image sequence in
// frame order.
package struct PinnedMedia: Equatable, Sendable {
    // MARK: - Property
    package let source: PinnedSource

    // The number of the page pinned, nil for every medium that is no page of a PDF.
    package var page: Int? {
        guard case let .page(_, page) = source else { return nil }
        return page
    }

    // The media time of each frame in frame order, nil for an image, a page, a sound file and a video whose picture
    // track presents no frame, which have no frames.
    package var frameTimes: [Double]? {
        switch source {
        case let .file(_, frameTimes):
            frameTimes

        case let .imageSequence(_, frameTimes):
            frameTimes

        case .page:
            nil
        }
    }

    // The number of frames a role can open: an image sequence has a frame per file, a video one per frame time, and an
    // image and a page the one frame 0.
    package var frameCount: Int {
        switch source {
        case let .imageSequence(files, _):
            files.count

        case let .file(_, frameTimes):
            frameTimes?.count ?? 1

        case .page:
            1
        }
    }

    // MARK: - Initializer
    package init(source: PinnedSource) {
        self.source = source
    }

    // MARK: - Public
    // The media time of the frame shown at the media time, nil for a still.
    func frameTime(at time: Double) -> Double? {
        frameTimes.map { frameTimes in frameTimes[frameIndex(at: time)] }
    }

    // The index of the frame shown at the media time. A still has the one frame 0.
    func frameIndex(at time: Double) -> Int {
        framePick(at: time).index
    }

    // The frame shown at the media time and the weight of the frame after it, which media without frame times, a
    // still and a page, has none of.
    func framePick(at time: Double) -> FramePick {
        FramePick(frameTimes: frameTimes ?? [], at: time)
    }

    // MARK: - Private
}
