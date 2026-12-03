//
//  FramePick.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// The frame media shows at a media time, of its frame timestamps in frame order (FRAMES-3 Rules): frame i is the frame
// whose presentation interval holds the media time, the last whose timestamp is at or before it, the two compared in
// whole microseconds, or the first where none is, since a media time before the first frame is clamped to it. Media
// without frame timestamps, a still, has the one frame 0. `blend` is the weight of frame i + 1 in the mixed picture a
// clip with `frameBlending` shows there, w = (m - tᵢ) / (tᵢ₊₁ - tᵢ) of the media time and the two timestamps in whole
// microseconds, in 64-bit floating point, and nil where w is 0, at or before frame i's timestamp, and where frame i is
// the last (FRAMES-31 The picture).
struct FramePick: Equatable, Sendable {
    // MARK: - Property
    let index: Int
    let blend: FrameBlend?

    // MARK: - Initializer
    init(
        frameTimes: [Double],
        at time: Double
    ) {
        self.init(frameTimes: frameTimes, atTicks: time.timeTicks)
    }

    // The frame shown at a media time of `ticks` whole microseconds.
    init(
        frameTimes: [Double],
        atTicks ticks: Int
    ) {
        var lower = 0
        var upper = frameTimes.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if frameTimes[middle].timeTicks <= ticks {
                lower = middle + 1
            } else {
                upper = middle
            }
        }

        guard lower > 0 else {
            self.index = 0
            self.blend = nil
            return
        }

        let index = lower - 1

        self.index = index
        guard index + 1 < frameTimes.count else {
            self.blend = nil
            return
        }

        let start = frameTimes[index].timeTicks
        let end = frameTimes[index + 1].timeTicks
        self.blend = FrameBlend(weight: Double(ticks - start) / Double(end - start))
    }

    // MARK: - Public
    // MARK: - Private
}
