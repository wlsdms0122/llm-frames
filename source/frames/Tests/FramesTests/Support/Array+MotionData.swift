//
//  Array+MotionData.swift
//  FramesTests
//
//  Created by JSilver on 11/25/26.
//

@testable import Frames

// Spans of samples, written as the motion data of a clip's `motion` (FRAMES-12 Motion data): `time` names the
// reference frame. Each sample writes its scale and rotation, and its quad where it has one.
extension Array where Element == [ClipMotionSample] {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func motionData(time: Double) -> String {
        let spans = map { span in "[\(span.map(Self.written).joined(separator: ", "))]" }

        return #"{ "time": \#(time), "spans": [\#(spans.joined(separator: ", "))] }"#
    }

    // MARK: - Private
    private static func written(_ sample: ClipMotionSample) -> String {
        let quad = sample.quad.map { quad in
            #", "quad": [\#(quad.corners.map { "[\($0.x), \($0.y)]" }.joined(separator: ", "))]"#
        }

        return #"{ "time": \#(sample.time), "position": [\#(sample.position.x), \#(sample.position.y)], "#
            + #""scale": \#(sample.scale), "rotation": \#(sample.rotation)\#(quad ?? "") }"#
    }
}

// Samples written as the motion data of one span.
extension Array where Element == ClipMotionSample {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func motionData(time: Double) -> String {
        [self].motionData(time: time)
    }

    // MARK: - Private
}
