//
//  TrackReportTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/29/26.
//

import Foundation
import Testing
import ToolSupport
@testable import Tracking

@Suite("TrackReport Tests")
struct TrackReportTests {
    // MARK: - Property
    private let target = Quad(
        topLeft: Point(x: 100, y: 200),
        topRight: Point(x: 260, y: 214),
        bottomRight: Point(x: 248, y: 306),
        bottomLeft: Point(x: 108, y: 292)
    )
    private let steps = [-2, -1, 0, 1, 2, 3]

    // MARK: - Initializer
    // MARK: - Test
    @Test("a sample's position is its frame's centroid, and its scale and rotation the known similarity of its frame")
    func fitsKnownSimilarity() throws {
        // Given
        let frames = steps.map { step in frame(step, quad: similar(step)) }

        // When
        let sut = TrackReport(time: 1, frames: frames, reference: 2, holdsQuads: false, minimumConfidence: 0.75)

        // Then
        #expect(sut.time == 1)
        #expect(sut.samples.map(\.time) == frames.map(\.time))
        for (step, sample) in zip(steps, sut.samples) {
            let (scale, rotation, move) = known(step)
            #expect(abs(sample.scale - scale) < 1e-9, "\(step)")
            #expect(abs(sample.rotation - rotation) < 1e-9, "\(step)")
            #expect(near(sample.position, Point(x: target.centroid.x + move.x, y: target.centroid.y + move.y)), "\(step)")
        }
        #expect(sut.samples[2] == MotionSample(time: 1, position: target.centroid, scale: 1, rotation: 0, quad: nil))
    }

    @Test("the motion its samples give takes the reference centroid to each frame's and is the fit to each frame's quad")
    func givesFittedMotion() throws {
        // Given
        let frames = steps.map { step in frame(step, quad: distorted(step)) }

        // When
        let sut = TrackReport(time: 1, frames: frames, reference: 2, holdsQuads: false, minimumConfidence: 0.75)

        // Then
        let reference = sut.samples[2]
        for (frame, sample) in zip(frames, sut.samples) {
            let carry = { (point: Point) in self.motion(point, sample: sample, reference: reference) }
            let fitted = TrackMotion(from: target.corners, to: frame.quad.corners).transform
            #expect(near(carry(reference.position), frame.quad.centroid), "\(frame.time)")
            #expect(target.corners.allSatisfy { near(carry($0), fitted.apply(to: $0)) }, "\(frame.time)")
            for offset in [Point(x: 0.01, y: 0), Point(x: -0.01, y: 0), Point(x: 0, y: 0.01), Point(x: 0, y: -0.01)] {
                let moved = { (point: Point) in Point(x: carry(point).x + offset.x, y: carry(point).y + offset.y) }
                #expect(residual(carry, to: frame.quad) < residual(moved, to: frame.quad), "\(frame.time)")
            }
        }
    }

    @Test(
        "a rotation past half a turn goes on turning from the reference frame, before it and after it",
        arguments: [
            ([0, 120, 200, 280, 370], 0),
            ([-370, -280, -200, -120, 0], 4)
        ] as [([Double], Int)]
    )
    func turnsPastHalfTurn(turns: [Double], reference: Int) throws {
        // Given
        let frames = turns.enumerated().map { index, turn in
            TrackedFrame(time: Double(index) * 0.04, quad: transformed(scale: 1, degrees: turn, move: Point(x: 0, y: 0)))
        }

        // When
        let sut = TrackReport(time: frames[reference].time, frames: frames, reference: reference, holdsQuads: false, minimumConfidence: 0.75)

        // Then
        #expect(zip(sut.samples.map(\.rotation), turns).allSatisfy { abs($0 - $1) < 1e-9 }, "\(sut.samples.map(\.rotation))")
    }

    @Test("the planar tracker's samples hold each frame's quad, and the point tracker's hold none", arguments: TrackerName.allCases)
    func holdsQuads(tracker: TrackerName) throws {
        // Given
        let frames = steps.map { step in frame(step, quad: distorted(step)) }

        // When
        let sut = TrackReport(time: 1, frames: frames, reference: 2, holdsQuads: tracker.measuresPerspective, minimumConfidence: 0.75)

        // Then
        #expect(sut.samples.map(\.quad) == frames.map { tracker == .planar ? $0.quad : nil })
    }

    @Test("the motion data is the time of --at and one span of samples, each number to the millionth")
    func writesMotionData() throws {
        // Given
        let square = Quad(Rectangle(x: 0, y: 0, width: 10, height: 10))
        let samples = [
            MotionSample(time: 0.36, position: Point(x: 4.0000004, y: 5), scale: 1.1234567, rotation: -0.0000001, quad: nil),
            MotionSample(time: 0.4, position: Point(x: 5, y: 5), scale: 1, rotation: 0, quad: square)
        ]
        let sut = TrackReport(time: 0.4, samples: samples, confidences: [1, 1])

        // When
        let text = JSONWriter().line(sut.motionData)

        // Then
        #expect(text == #"{"time": 0.4, "spans": [[{"time": 0.36, "position": [4, 5], "scale": 1.123457, "rotation": 0}, "#
            + #"{"time": 0.4, "position": [5, 5], "scale": 1, "rotation": 0, "#
            + #""quad": [[0, 0], [10, 0], [10, 10], [0, 10]]}]]}"#)
    }

    @Test(
        "each sample's frame's confidence is kept, and the frames below the least are told as runs of neighbouring frames, each from its first frame's time to its last's",
        arguments: [
            ([1, 1, 1, 1, 1, 0.75], []),
            ([1, 0.2, 1, 1, 1, 1], [0.96...0.96]),
            ([0.1, 0.7, 1, 0.5, 0, 0], [0.92...0.96, 1.04...1.12])
        ] as [([Double], [ClosedRange<Double>])]
    )
    func groupsLowConfidenceFrames(confidences: [Double], runs: [ClosedRange<Double>]) throws {
        // Given
        let frames = zip(steps, confidences).map { step, confidence in
            TrackedFrame(time: (1 + 0.04 * Double(step)).roundedTime, quad: similar(step), confidence: confidence)
        }

        // When
        let sut = TrackReport(time: 1, frames: frames, reference: 2, holdsQuads: false, minimumConfidence: 0.75)

        // Then
        #expect(sut.confidences == confidences)
        #expect(sut.lowConfidence == runs)
    }

    @Test("the report form is the motion data, the confidences and the runs below the least, and the motion form the motion data alone")
    func printsEachForm() throws {
        // Given
        let samples = [
            MotionSample(time: 0.36, position: Point(x: 4, y: 5), scale: 1, rotation: 0, quad: nil),
            MotionSample(time: 0.4, position: Point(x: 5, y: 5), scale: 1, rotation: 0, quad: nil)
        ]
        let sut = TrackReport(time: 0.36, samples: samples, confidences: [1, 0.12345], lowConfidence: [0.4...0.4])
        let writer = JSONWriter()
        let motion = #"{"time": 0.36, "spans": [[{"time": 0.36, "position": [4, 5], "scale": 1, "rotation": 0}, "#
            + #"{"time": 0.4, "position": [5, 5], "scale": 1, "rotation": 0}]]}"#

        // When
        let printed = PrintedForm.allCases.map { writer.line(sut.printed(as: $0)) }

        // Then
        #expect(
            printed == [motion, #"{"motion": "# + motion + #", "confidence": [1, 0.123], "lowConfidence": [[0.4, 0.4]]}"#]
        )
    }

    // MARK: - Private
    private func frame(
        _ step: Int,
        quad: Quad
    ) -> TrackedFrame {
        TrackedFrame(time: (1 + 0.04 * Double(step)).roundedTime, quad: quad)
    }

    // The similarity of a frame, as its scale, its rotation in degrees and its move of the target's centroid.
    private func known(_ step: Int) -> (scale: Double, rotation: Double, move: Point) {
        (1 + 0.1 * Double(step), 4.5 * Double(step), Point(x: 12 * Double(step), y: -5 * Double(step)))
    }

    // The target itself on the reference frame, step 0.
    private func similar(_ step: Int) -> Quad {
        guard step != 0 else { return target }

        let (scale, rotation, move) = known(step)

        return transformed(scale: scale, degrees: rotation, move: move)
    }

    // The target scaled and turned about its centroid, and moved.
    private func transformed(
        scale: Double,
        degrees: Double,
        move: Point
    ) -> Quad {
        let center = target.centroid
        let angle = degrees * .pi / 180
        let corners = target.corners.map { corner in
            let x = corner.x - center.x
            let y = corner.y - center.y

            return Point(
                x: center.x + move.x + scale * (cos(angle) * x - sin(angle) * y),
                y: center.y + move.y + scale * (sin(angle) * x + cos(angle) * y)
            )
        }

        return Quad(topLeft: corners[0], topRight: corners[1], bottomRight: corners[2], bottomLeft: corners[3])
    }

    // The similarity image of a frame distorted by a perspective about its centroid, so no similarity takes the target
    // to it.
    private func distorted(_ step: Int) -> Quad {
        guard step != 0 else { return target }

        let quad = similar(step)
        let center = quad.centroid
        let g = 0.0012 * Double(step)
        let h = -0.0009 * Double(step)
        let corners = quad.corners.map { corner in
            let x = corner.x - center.x
            let y = corner.y - center.y
            let w = 1 + g * x + h * y

            return Point(x: center.x + x / w, y: center.y + y / w)
        }

        return Quad(topLeft: corners[0], topRight: corners[1], bottomRight: corners[2], bottomLeft: corners[3])
    }

    // M(x) = (s / s₀) R(θ - θ₀) (x - p₀) + p of FRAMES-12, from a sample and the reference frame's.
    private func motion(
        _ point: Point,
        sample: MotionSample,
        reference: MotionSample
    ) -> Point {
        let scale = sample.scale / reference.scale
        let angle = (sample.rotation - reference.rotation) * .pi / 180
        let x = point.x - reference.position.x
        let y = point.y - reference.position.y

        return Point(
            x: scale * (cos(angle) * x - sin(angle) * y) + sample.position.x,
            y: scale * (sin(angle) * x + cos(angle) * y) + sample.position.y
        )
    }

    // The sum of the squared distances from the target's corners carried by a map to a quad's corners.
    private func residual(
        _ map: (Point) -> Point,
        to quad: Quad
    ) -> Double {
        zip(target.corners.map(map), quad.corners).map { pow($0.x - $1.x, 2) + pow($0.y - $1.y, 2) }.reduce(0, +)
    }

    private func near(
        _ point: Point,
        _ other: Point
    ) -> Bool {
        abs(point.x - other.x) < 1e-9 && abs(point.y - other.y) < 1e-9
    }
}
