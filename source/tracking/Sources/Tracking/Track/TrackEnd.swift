//
//  TrackEnd.swift
//  Tracking
//
//  Created by JSilver on 12/3/26.
//

// Where tracking ended in one direction before the frames asked did: `time` is the media time of the first frame not
// tracked, and `reason` why it was not, the tracker having lost the target there or its confidence lying below the
// least where tracking stops below it.
struct TrackEnd: Equatable, Sendable {
    enum Reason: Equatable, Sendable {
        case lost
        case belowConfidence
    }

    // MARK: - Property
    let time: Double
    let reason: Reason

    // MARK: - Initializer
    init(
        time: Double,
        reason: Reason
    ) {
        self.time = time
        self.reason = reason
    }

    // MARK: - Public
    // MARK: - Private
}
