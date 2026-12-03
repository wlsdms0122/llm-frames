//
//  ClipMotionPlan.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// What clip motion decided for a sequence: the time plan with the visible window of each connected or sequence clip
// with `motion` narrowed to the instants that show a frame a span covers and the ranges inside it no span covers, and
// the motion of each storyline clip and each other clip, in the time plan's order, nil for a clip without `motion`.
struct ClipMotionPlan: Equatable, Sendable {
    // MARK: - Property
    let time: TimePlan
    let storyline: [ClipMotion?]
    let clips: [TimedClipMotion?]

    // MARK: - Initializer
    init(
        time: TimePlan,
        storyline: [ClipMotion?],
        clips: [TimedClipMotion?]
    ) {
        self.time = time
        self.storyline = storyline
        self.clips = clips
    }

    // MARK: - Public
    // MARK: - Private
}
