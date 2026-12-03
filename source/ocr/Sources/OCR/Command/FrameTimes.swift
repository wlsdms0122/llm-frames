//
//  FrameTimes.swift
//  OCR
//
//  Created by JSilver on 11/17/26.
//

import ToolSupport

// The media times a medium is read at, and the arguments of the `frames extract` that writes the frame shown at each.
// Without `--at` or a range a video or an image sequence is read at time 0. `--at` and `--from` lie in
// `[0, duration)`, `--to` at most at the duration, after `--from`, and `--step` is at least a microsecond. A still
// takes neither `--at` nor a range. Each stop names the option the tool was given, before frames runs.
struct FrameTimes: Sendable {
    // MARK: - Property
    // MARK: - Initializer
    init() { }

    // MARK: - Public
    func times(
        _ selection: TimeSelection,
        of medium: Medium,
        file: String
    ) throws -> [Double] {
        guard case let .timed(end) = medium.kind else {
            guard selection == .start else { throw RecognizeError.timeOnStill(file: file) }

            return [0]
        }

        switch selection {
        case .start:
            return [0]

        case let .at(time):
            try check("--at", time, end: end, file: file)
            return [time]

        case let .range(range):
            guard range.step.timeTicks > 0 else { throw RecognizeError.nonPositiveStep(step: range.step) }

            let start = range.start
            let stop = range.last(end: end)
            try check("--from", start, end: end, file: file)
            guard stop.timeTicks <= end.timeTicks else {
                throw RecognizeError.afterMediaEnd(option: "--to", time: stop, file: file, end: end)
            }
            guard start.timeTicks < stop.timeTicks else { throw RecognizeError.emptyRange(from: start, to: stop) }

            return range.times(before: stop)
        }
    }

    // The time options of `frames extract` that write the frames of `times`: a range as it was asked, which extract
    // steps through by the same rule, and one time as a range from it with a step of the whole duration, which holds
    // that time alone.
    func extractOptions(
        _ selection: TimeSelection,
        of medium: Medium
    ) -> [String] {
        guard case let .timed(end) = medium.kind else { return [] }

        let number = JSONWriter().number
        switch selection {
        case .start:
            return ["--from", "0", "--step", number(end)]

        case let .at(time):
            return ["--from", number(time), "--step", number(end)]

        case let .range(range):
            return (range.from.map { ["--from", number($0)] } ?? [])
                + (range.to.map { ["--to", number($0)] } ?? [])
                + ["--step", number(range.step)]
        }
    }

    // MARK: - Private
    // A time a frame is read at lies in the media, [0, end).
    private func check(
        _ option: String,
        _ time: Double,
        end: Double,
        file: String
    ) throws {
        guard time.timeTicks >= 0 else {
            throw RecognizeError.beforeMediaStart(option: option, time: time, file: file)
        }
        guard time.timeTicks < end.timeTicks else {
            throw RecognizeError.atOrAfterMediaEnd(option: option, time: time, file: file, end: end)
        }
    }
}
