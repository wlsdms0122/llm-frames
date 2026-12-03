//
//  TrackedFrame.swift
//  Tracking
//
//  Created by JSilver on 11/16/26.
//

// The target's quad in media pixels on the frame at `time`, in media seconds, as a tracker reports it, and its
// confidence, from 0 to 1, how far what the tracker measured on the frame bears out that the quad is the target's.
struct TrackedFrame: Equatable, Sendable {
    // MARK: - Property
    let time: Double
    let quad: Quad
    let confidence: Double

    // MARK: - Initializer
    init(
        time: Double,
        quad: Quad,
        confidence: Double = 1
    ) {
        self.time = time
        self.quad = quad
        self.confidence = confidence
    }

    // MARK: - Public
    // MARK: - Private
}
