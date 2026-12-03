//
//  MotionDataRefusal.swift
//  Frames
//
//  Created by JSilver on 11/21/26.
//

// Why motion data stops at resolve on the frames of its motion's media (FRAMES-12 Motion data): a written sample is a
// value, checked as every written value is. A sample's refusal names the sample, a span's the span, and `uncoveredTime`
// the data's `time`. The media times are the timestamps of the frames a quad is wrong on and of the reference frame.
enum MotionDataRefusal: Equatable, Sendable {
    case outsideMedia
    case outOfOrder
    case sameFrame
    case spansOutOfOrder
    case spansOverlap
    case notConvex(time: Double)
    case mirrored(time: Double, reference: Double)
    case uncoveredTime(time: Double)

    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
