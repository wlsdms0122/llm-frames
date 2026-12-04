//
//  TimelineSource.swift
//  Frames
//
//  Created by JSilver on 12/4/26.
//

// The media times a clip's time map asks for over the range it plays, `[start, end]` in media seconds, before the
// media's frames pin them or its length clamps them. `end` is nil where the media's own end gives it.
struct TimelineSource: Equatable, Sendable {
    // MARK: - Property
    let start: Double
    let end: Double?

    // MARK: - Initializer
    init(
        start: Double,
        end: Double?
    ) {
        self.start = start
        self.end = end
    }

    // MARK: - Public
    // MARK: - Private
}
