//
//  ResolvedStoryline.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// A resolved sequence's storyline: its entries in order, each one's incoming transition written on it.
struct ResolvedStoryline: Equatable, Sendable {
    // MARK: - Property
    let entries: [ResolvedStorylineClip]

    // MARK: - Initializer
    init(entries: [ResolvedStorylineClip]) {
        self.entries = entries
    }

    // MARK: - Public
    // An entry's drawn range, which reaches into the transitions at its two ends, one of them written on the next
    // entry.
    func drawnRange(ofEntry index: Int) -> TimeRange {
        let entry = entries[index]
        let outgoing = entries.indices.contains(index + 1) ? entries[index + 1].transition : nil

        return TimeRange(
            drawing: TimeRange(start: entry.start, end: entry.end),
            incoming: entry.transition.map { TimeRange(start: $0.start, end: $0.end) },
            outgoing: outgoing.map { TimeRange(start: $0.start, end: $0.end) }
        )
    }

    // MARK: - Private
}
