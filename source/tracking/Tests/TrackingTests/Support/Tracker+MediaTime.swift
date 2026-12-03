//
//  Tracker+MediaTime.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import ToolSupport
@testable import Tracking

extension Tracker {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // Tracks `target` from the frame shown at media time `time`, as the tool picks it.
    func track(
        _ target: Quad,
        in pictures: PictureList,
        atMediaTime time: Double,
        over range: ClosedRange<Double>
    ) throws -> [TrackedFrame] {
        let start = pictures.frameTimes.lastIndex { $0.roundedTime <= time.roundedTime } ?? 0

        return try track(target, in: pictures, atFrame: start, over: range)
    }

    // MARK: - Private
}
