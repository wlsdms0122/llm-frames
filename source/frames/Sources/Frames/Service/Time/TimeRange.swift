//
//  TimeRange.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// `[start, end)`: every range and window holds its start and not its end, so a frame at an edit point belongs to
// the clip that starts there.
struct TimeRange: Equatable, Sendable {
    // MARK: - Property
    let start: Double
    let end: Double

    var length: Double {
        end - start
    }

    // MARK: - Initializer
    init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }

    // The range a storyline entry draws in: its edit range, widened by the transition that brings it in and the one
    // that takes it out (FRAMES-8).
    init(
        drawing edit: TimeRange,
        incoming: TimeRange?,
        outgoing: TimeRange?
    ) {
        self.init(start: min(edit.start, incoming?.start ?? edit.start), end: max(edit.end, outgoing?.end ?? edit.end))
    }

    // MARK: - Public
    func contains(_ time: Double) -> Bool {
        start <= time && time < end
    }

    func intersection(_ other: TimeRange) -> TimeRange? {
        let range = TimeRange(start: max(start, other.start), end: min(end, other.end))
        guard range.start < range.end else { return nil }

        return range
    }

    // The parts of the range that none of `ranges` holds, in time order, for ranges in any order that may overlap. A
    // part no longer than half the time resolution is dropped, since every time is written to the resolution.
    func subtracting(_ ranges: [TimeRange]) -> [TimeRange] {
        var parts: [TimeRange] = []
        var start = self.start
        for range in ranges.sorted(by: { $0.start < $1.start }) where range.end > start {
            if range.start > start {
                parts.append(TimeRange(start: start, end: min(range.start, end)))
            }
            start = range.end
            guard start < end else { break }
        }
        if start < end {
            parts.append(TimeRange(start: start, end: end))
        }

        return parts.filter { $0.length > .timeResolution / 2 }
    }

    // The instant of the range nearest to `time`, so what is evaluated on the range holds its edge values outside it.
    // The end is not in the range, so its last instant is one time resolution before it.
    func held(_ time: Double) -> Double {
        min(max(time, start), end - .timeResolution)
    }

    // MARK: - Private
}
