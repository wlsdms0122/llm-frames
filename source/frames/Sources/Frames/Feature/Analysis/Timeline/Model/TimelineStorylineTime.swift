//
//  TimelineStorylineTime.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// What a storyline clip gives at the sequence time `timeline --at` names: what its time map gives there (FRAMES-8), its
// clip time and the media time it shows, nil for a solid, which has no media, the frame after it and its weight where
// it shows a mixed picture, nil where it shows one frame or none, and where it lies there.
struct TimelineStorylineTime: Equatable, Sendable {
    // MARK: - Property
    let clipTime: Double
    let mediaTime: Double?
    let frameBlend: TimelineFrameBlend?
    let geometry: TimelineGeometry

    // MARK: - Initializer
    init(
        clipTime: Double,
        mediaTime: Double?,
        frameBlend: TimelineFrameBlend? = nil,
        geometry: TimelineGeometry
    ) {
        self.clipTime = clipTime
        self.mediaTime = mediaTime
        self.frameBlend = frameBlend
        self.geometry = geometry
    }

    // MARK: - Public
    // MARK: - Private
}
