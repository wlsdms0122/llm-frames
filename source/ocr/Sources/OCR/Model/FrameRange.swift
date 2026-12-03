//
//  FrameRange.swift
//  OCR
//
//  Created by JSilver on 11/17/26.
//

import ToolSupport

// The times `--from`, `--to` and `--step` ask for, in seconds: from + k × step for every k whose time, measured to the
// microsecond, is before `to`, the rule `frames extract` writes a time step by. `from` defaults to 0 and `to` to the
// end of the media.
struct FrameRange: Equatable, Sendable {
    // MARK: - Property
    let from: Double?
    let to: Double?
    let step: Double

    // The first time, 0 when `from` is not given.
    var start: Double {
        from ?? 0
    }

    // MARK: - Initializer
    init(
        from: Double?,
        to: Double?,
        step: Double
    ) {
        self.from = from
        self.to = to
        self.step = step
    }

    // MARK: - Public
    // The time the range stops before, the end of the media when `to` is not given.
    func last(end: Double) -> Double {
        to ?? end
    }

    // from + k × step for every k whose time, measured to the microsecond, is before `last`, each rounded to the
    // microsecond. Each time is from + k × step, not a running sum, so no rounding builds up over a long range.
    func times(before last: Double) -> [Double] {
        guard step.timeTicks > 0 else { return [] }

        var times: [Double] = []
        while true {
            let time = start + Double(times.count) * step
            guard time.timeTicks < last.timeTicks else { break }

            times.append(time.roundedTime)
        }

        return times
    }

    // MARK: - Private
}
