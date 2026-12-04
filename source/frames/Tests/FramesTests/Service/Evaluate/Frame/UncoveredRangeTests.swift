//
//  UncoveredRangeTests.swift
//  FramesTests
//
//  Created by JSilver on 11/28/26.
//

import Testing

@testable import Frames

// `/abs/footage.mp4` has a frame every 0.1 media seconds. Its storyline clip plays media [1, 3) over the edit range
// [0, 2), and a connected clip's `at` is in that media time, so at sequence time t it shows media time t + 1. The motion
// data has a span over the frames from media second 1 to 1.5 and one from 1.9 to 2.9, its reference frame at 1.5 and
// the thing moved 10 pixels down per media second from there, so no span covers the frames at 1.6, 1.7 and 1.8, shown
// from sequence time 0.6 to 0.9.
@Suite("UncoveredRange Tests")
struct UncoveredRangeTests {
    // MARK: - Property
    private let sut = Evaluator()
    private let total = Rectangle(x: 100, y: 100, width: 200, height: 40)

    // MARK: - Initializer
    // MARK: - Test
    @Test("motion data of two spans resolves, and the clip is left out where the frames between them are shown")
    func resolvesUncoveredRange() throws {
        // Given
        let document = #"""
            { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion()) }
            """#

        // When
        let sequence = try resolved(document)

        // Then
        let clip = try #require(sequence.clips.first { $0.id == "box" })
        #expect(clip.start == 0)
        #expect(clip.end == 2)
        #expect(clip.uncovered == [TimeRange(start: 0.6, end: 0.9)])
    }

    @Test("a resolved clip's uncovered ranges are written and read back")
    func roundTripsUncoveredRange() throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion()) }
            """#)

        // When
        let text = ResolvedDocumentWriter().write(sequence)
        let read = try ResolvedDocumentReader().read(text)

        // Then
        #expect(read == sequence)
        #expect(text.contains(#""uncovered": ["#))
    }

    @Test(
        "a clip is drawn before and after the frames no span covers and not over them",
        arguments: [
            (0.3, true),
            (0.55, true),
            (0.6, false),
            (0.75, false),
            (0.9, true),
            (1.5, true)
        ]
    )
    func leavesClipOut(
        time: Double,
        isDrawn: Bool
    ) throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion()) }
            """#)

        // When
        let list = sut.displayList(of: sequence, at: time)

        // Then
        #expect(list.items.contains { $0.origin?.id == "box" } == isDrawn)
    }

    @Test("a clip parented to a clip left out takes the motion of the last covered frame before the frames no span covers")
    func holdsChildOnLastCoveredFrame() throws {
        // Given
        // Sequence time 0.55 shows media 1.55, the frame at 1.5, the last covered before the frames no span covers.
        let sequence = try resolved(#"""
            { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion()) },
            { "id": "child", "kind": "title", "text": "a", "style": "title", "parent": "box", "position": [0, 0], "at": [1, 3] }
            """#)

        // When
        let lastCovered = try transform(of: "child", in: sut.displayList(of: sequence, at: 0.55))
        let uncovered = try transform(of: "child", in: sut.displayList(of: sequence, at: 0.75))
        let coveredAgain = try transform(of: "child", in: sut.displayList(of: sequence, at: 0.95))

        // Then
        #expect(uncovered == lastCovered)
        #expect(coveredAgain != lastCovered)
    }

    @Test("a clip parented to a clip left out before its first covered frame takes the motion of the first covered frame")
    func holdsChildOnFirstCoveredFrame() throws {
        // Given
        // The spans cover media second 1.3 to 1.5 and 1.9 to 2.9, so the box is visible from sequence time 0.3, and
        // the child before it takes the frame at 1.3.
        let sequence = try resolved(#"""
            { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion(spans: [[1.3, 1.4, 1.5], (19...29).map { Double($0) / 10 }])) },
            { "id": "child", "kind": "title", "text": "a", "style": "title", "parent": "box", "position": [0, 0], "at": [1, 3] }
            """#)

        // When
        let before = try transform(of: "child", in: sut.displayList(of: sequence, at: 0.1))
        let firstCovered = try transform(of: "child", in: sut.displayList(of: sequence, at: 0.35))
        let later = try transform(of: "child", in: sut.displayList(of: sequence, at: 0.45))

        // Then
        #expect(sequence.clips.first { $0.id == "box" }?.start == 0.3)
        #expect(before == firstCovered)
        #expect(later != firstCovered)
    }

    @Test("a keyframe at a time no span covers is brought back through the motion of the last covered frame before it")
    func bringsKeyframeBackThroughLastCoveredFrame() throws {
        // Given
        // The reference frame is at media second 1.3. The keyframe at 1.7 lies on a frame no span covers, so it is
        // brought back through the motion of the frame at 1.5, 2 pixels down, to y 98, and the one at 2.9 through its
        // own, 16 pixels down, to y 84. Sequence time 1.3 shows media 2.3, halfway between them, where the area
        // brought back is at y 91 and the motion carries it 10 pixels down, 1 below the still box.
        let sequence = try resolved(#"""
            { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "at": [1, 3], "motion": \#(motion(at: 1.3, spans: [[1.3, 1.4, 1.5], (19...29).map { Double($0) / 10 }])),
              "keyframes": [ { "at": 1.7, "area": [100, 100, 200, 40] }, { "at": 2.9, "area": [100, 100, 200, 40] } ] },
            { "id": "still", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3] }
            """#)

        // When
        let between = sut.displayList(of: sequence, at: 1.3)
        let onKeyframe = sut.displayList(of: sequence, at: 1.9)

        // Then
        let scale = try #require(between.items.first { $0.origin?.id == "still" }).transform.d
        let box = try rectangle(of: "box", in: between)
        let still = try rectangle(of: "still", in: between)
        #expect(abs(box.y - (still.y + 1 * scale)) < 1e-9)
        #expect(abs(box.x - still.x) < 1e-9)
        #expect(abs(try rectangle(of: "box", in: onKeyframe).y - (try rectangle(of: "still", in: onKeyframe).y)) < 1e-9)
    }

    @Test("a track matte whose clip is left out holds no item there")
    func leavesMatteSourceOut() throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion()) },
            { "id": "plate", "kind": "rect", "fill": "#FF0000", "parent": "footage", "area": [0, 0, 600, 600], "at": [1, 3],
              "trackMatte": { "clip": "box", "mode": "alpha" } }
            """#)

        // When
        let covered = try matteItems(of: "plate", in: sut.displayList(of: sequence, at: 0.3))
        let uncovered = try matteItems(of: "plate", in: sut.displayList(of: sequence, at: 0.75))

        // Then
        #expect(covered > 0)
        #expect(uncovered == 0)
    }

    @Test("timeline gives where a clip is left out beside its visible window")
    func reportsUncoveredRange() throws {
        // Given
        let reporter = TimelineReporter(planner: Fixture.documentPlanner)
        let document = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [
                { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3, "connected": [
                    { "id": "box", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion()) } ] } ] }
            """#)

        // When
        let report = try reporter.report(of: document)

        // Then
        let entry = try #require(report.machineOutput.objectValue?["clips"]?.arrayValue?.first?.objectValue)
        #expect(entry["visible"]?.written == "[0, 2]")
        #expect(entry["uncovered"]?.written == "[[0.6, 0.9]]")
        #expect(report.text.contains("  visible [0, 2)  uncovered [0.6, 0.9)  source -  sound -  "))
    }

    // MARK: - Private
    // The motion data of the thing with a span on each list of `spans`, moved 10 pixels down per media second from the
    // frame at `time`.
    private func motion(
        at time: Double = 1.5,
        spans: [[Double]] = [(10...15).map { Double($0) / 10 }, (19...29).map { Double($0) / 10 }]
    ) -> String {
        spans.map { frames in
            frames.map { frame in
                ClipMotionSample(time: frame, position: Point(x: total.center.x, y: total.center.y + 10 * (frame - time)))
            }
        }
        .motionData(time: time)
    }

    private func resolved(_ connected: String) throws -> ResolvedSequence {
        let document = #"""
            { "kind": "sequence", "storyline": [
                { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3, "connected": [ \#(connected) ] } ] }
            """#

        return try ResolvedSequence(plan: Fixture.documentPlanner.plan(Fixture.json(document)), hashes: FileHashTable())
    }

    private func transform(
        of id: String,
        in list: DisplayList
    ) throws -> AffineTransform {
        try #require(list.items.first { $0.origin?.id == id }).transform
    }

    // The number of items the track matte of a clip's item holds.
    private func matteItems(
        of id: String,
        in list: DisplayList
    ) throws -> Int {
        try #require(list.items.first { $0.origin?.id == id }?.trackMatte).source.items.count
    }

    // The rectangle of a clip's path carried by its item's transform to output pixels.
    private func rectangle(
        of id: String,
        in list: DisplayList
    ) throws -> Rectangle {
        let item = try #require(list.items.first { $0.origin?.id == id })
        let rectangle: Rectangle? = if case let .path(path) = item.content, case let .rect(rectangle, _) = path.geometry {
            rectangle
        } else {
            nil
        }

        return Rectangle(bounding: item.transform.apply(toCornersOf: try #require(rectangle)))
    }
}
