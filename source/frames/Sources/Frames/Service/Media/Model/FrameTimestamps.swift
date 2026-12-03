//
//  FrameTimestamps.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// The frame timestamps of a timed clip's media (FRAMES-3 Rules, FRAMES-19), which its media clock clamps its media
// time to and holds at past `out`: a video's or an image sequence's timestamps in frame order, at least one, or, for a
// nested sequence, which has no frames of its own and whose time runs on between its clips' frames, its duration, so
// its pictures lie on `[0, duration)` in whole microseconds. Resolve and the resolved document both take a clip's
// frame timestamps from here.
enum FrameTimestamps: Equatable, Sendable {
    case frames([Double])
    case sequence(duration: Double)

    // MARK: - Property
    // The first and last media time a picture exists at. A sequence shorter than a microsecond has one frame, at 0.
    var bounds: ClosedRange<Double> {
        switch self {
        case let .frames(frameTimes):
            frameTimes[0]...frameTimes[frameTimes.count - 1]

        case let .sequence(duration):
            0...max(duration - .timeResolution, 0)
        }
    }

    // MARK: - Initializer
    // Nil for media without frame times, a still, a sound and a video whose picture track presents no frame, which has
    // no frames to hold.
    init?(frameTimes: [Double]) {
        guard !frameTimes.isEmpty else { return nil }

        self = .frames(frameTimes)
    }

    // MARK: - Public
    // The media time a clip that does not loop holds past `out`: the timestamp of the frame shown at the microsecond
    // before `out`, the last frame that starts before `out` or the first where none does, so the picture held is that
    // frame alone (FRAMES-8), and for a nested sequence the microsecond before `out`.
    func held(before out: Double) -> Double {
        switch self {
        case let .frames(frameTimes):
            frameTimes[FramePick(frameTimes: frameTimes, atTicks: out.timeTicks - 1).index]

        case .sequence:
            out - .timeResolution
        }
    }

    // MARK: - Private
}
