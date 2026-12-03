//
//  TimelineFrameBlend.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// The second frame of the mixed picture a clip shows at the time `timeline --at` names, as its entry's `frameBlend`
// gives it (FRAMES-23): the pinned media time of frame i + 1 and its weight in the mix (FRAMES-31 The picture).
struct TimelineFrameBlend: Equatable, Sendable {
    // MARK: - Property
    let mediaTime: Double
    let weight: Double

    // MARK: - Initializer
    init(
        mediaTime: Double,
        weight: Double
    ) {
        self.mediaTime = mediaTime
        self.weight = weight
    }

    // The blend at `time` of media whose frames start at `frameTimes`, nil where its picture is one frame.
    init?(
        frameTimes: [Double],
        at time: Double
    ) {
        let pick = FramePick(frameTimes: frameTimes, at: time)
        guard let blend = pick.blend else { return nil }

        self.init(mediaTime: frameTimes[pick.index + 1], weight: blend.weight)
    }

    // MARK: - Public
    // MARK: - Private
}
