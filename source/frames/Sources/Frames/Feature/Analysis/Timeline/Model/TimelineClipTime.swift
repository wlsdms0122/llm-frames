//
//  TimelineClipTime.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// What a connected or sequence clip gives at the sequence time `timeline --at` names: what its time map gives there
// (FRAMES-8), the media time it shows, nil for a clip without media (a title, a shape, an adjustment clip), which has no
// media time, the frame after it and its weight where it shows a mixed picture, nil where it shows one frame or none,
// and where it lies there. Such a clip has no clip time of its own.
struct TimelineClipTime: Equatable, Sendable {
    // MARK: - Property
    let mediaTime: Double?
    let frameBlend: TimelineFrameBlend?
    let geometry: TimelineGeometry

    // MARK: - Initializer
    init(
        mediaTime: Double?,
        frameBlend: TimelineFrameBlend? = nil,
        geometry: TimelineGeometry
    ) {
        self.mediaTime = mediaTime
        self.frameBlend = frameBlend
        self.geometry = geometry
    }

    // MARK: - Public
    // MARK: - Private
}
