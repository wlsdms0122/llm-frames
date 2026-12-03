//
//  TimelineMotion.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// Where a motion on a clip lies (FRAMES-12 The motion's media): the place of the clip whose video or image sequence is
// the motion's media, and the pinned media times of the first and the last frame of it the clip shows while it is
// drawn.
struct TimelineMotion: Equatable, Sendable {
    // MARK: - Property
    let clip: String
    let first: Double
    let last: Double

    // MARK: - Initializer
    init(
        clip: String,
        first: Double,
        last: Double
    ) {
        self.clip = clip
        self.first = first
        self.last = last
    }

    // MARK: - Public
    // MARK: - Private
}
