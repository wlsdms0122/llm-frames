//
//  MediumFrames.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

import ToolSupport

// The frames of a video or an image sequence, as `probe --frames` reports them: the media time of each, in order, the
// size of the picture in media pixels, and the medium's duration, for an image sequence its frame count over its
// rate.
struct MediumFrames: Equatable, Sendable {
    // MARK: - Property
    let frameTimes: [Double]
    let picture: Rectangle
    let duration: Double

    // MARK: - Initializer
    init(
        frameTimes: [Double],
        picture: Rectangle,
        duration: Double
    ) {
        self.frameTimes = frameTimes
        self.picture = picture
        self.duration = duration
    }

    // MARK: - Public
    // The index of the frame shown at the media time: the last that starts at or before it, or the first before the
    // media starts.
    func frameIndex(at time: Double) -> Int {
        frameTimes.lastIndex { $0.roundedTime <= time.roundedTime } ?? 0
    }

    // MARK: - Private
}
