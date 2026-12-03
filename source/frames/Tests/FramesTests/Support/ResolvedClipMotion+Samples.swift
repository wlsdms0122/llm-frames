//
//  ResolvedClipMotion+Samples.swift
//  FramesTests
//
//  Created by JSilver on 11/18/26.
//

@testable import Frames

// A motion on `/abs/footage.mp4` as resolve writes it, whose reference frame is at `mediaTime` and whose media has a frame
// at each sample's time and no other, so a media time between two samples shows the earlier one's frame.
extension ResolvedClipMotion {
    // MARK: - Property
    // MARK: - Initializer
    init(
        mediaTime: Double,
        samples: [ClipMotionSample]
    ) {
        self.init(mediaTime: mediaTime, spans: [samples])
    }

    init(
        mediaTime: Double,
        spans: [[ClipMotionSample]]
    ) {
        let frameTimes = spans.flatMap { $0.map(\.time) }
        self.init(
            media: PinnedMedia(
                source: .file(
                    PinnedFile(path: "/abs/footage.mp4", sha256: String(repeating: "0", count: 64)),
                    frameTimes: frameTimes
                )
            ),
            motion: ClipMotion(
                mediaTime: mediaTime,
                spans: spans.map(ClipMotionSpan.init(samples:)),
                frameTimes: frameTimes
            )
        )
    }

    // MARK: - Public
    // MARK: - Private
}
