//
//  MotionDataTests.swift
//  FramesTests
//
//  Created by JSilver on 11/16/26.
//

import Testing

@testable import Frames

// `/abs/footage.mp4` has a frame every 0.1 media seconds over 4 seconds. Its storyline clip plays media [1, 3) over the
// edit range [0, 2), and a connected clip's `at` is in that media time, so at sequence time t it shows media time t + 1.
@Suite("MotionData Tests")
struct MotionDataTests {
    // MARK: - Property
    private static let forms = #"A motion is motion data {time, spans}, or a request {"tool": "<pack>/<name>", ...} for a tool that fills it"#
    private static let square = "[[0, 0], [100, 0], [100, 100], [0, 100]]"
    private static let mirrored = "[[100, 0], [0, 0], [0, 100], [100, 100]]"
    // Strictly convex and of the square's orientation, while the quad halfway between the two is not convex: its
    // corners there are [0, 100], [0, 50], [50, 50] and [100, 0].
    private static let folding = "[[0, 200], [-100, 100], [0, 0], [200, -100]]"

    private let checker = KeyChecker(mediaKinds: Fixture.mediaKinds)

    // MARK: - Initializer
    // MARK: - Test
    @Test("motion data, a time and its spans of samples, passes the key check")
    func takesMotionData() throws {
        // Given
        let document = try document(motion: #"""
            { "time": 1, "spans": [ [ { "time": 1, "position": [200, 120] }, { "time": 1.1, "position": [200, 121], "scale": 1.1, "rotation": -3 } ] ] }
            """#)

        // When, Then
        try checker.check(document: document)
    }

    @Test(
        "motion data that is not an object, lacks a key or holds another, or whose samples are wrong stops where it is written",
        arguments: [
            (
                "true",
                "storyline[0]#footage.connected[0].motion (rect): expected an object (motion), found true. \(forms)"
            ),
            (
                #"{ "spans": [ [ { "time": 1, "position": [0, 0] } ] ] }"#,
                #"storyline[0]#footage.connected[0].motion (motion): missing key "time". \#(forms)"#
            ),
            (
                #"{ "time": 1 }"#,
                #"storyline[0]#footage.connected[0].motion (motion): missing key "spans". \#(forms)"#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0] } ] ], "speed": 2 }"#,
                #"storyline[0]#footage.connected[0].motion (motion): unknown key "speed". Allowed: time, spans. \#(forms)"#
            ),
            (
                #"{ "time": 1, "spans": [] }"#,
                "storyline[0]#footage.connected[0].motion.spans (motion): holds no span, and motion data holds at least one"
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0] } ], [] ] }"#,
                "storyline[0]#footage.connected[0].motion.spans[1] (span): holds no sample, and a span holds at least one"
            ),
            (
                #"{ "time": 1, "spans": [ { "time": 1, "position": [0, 0] } ] }"#,
                #"storyline[0]#footage.connected[0].motion.spans[0] (motion): expected a list, found an object"#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1 } ] ] }"#,
                #"storyline[0]#footage.connected[0].motion.spans[0][0] (motion sample): missing key "position""#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "position": [0, 0] } ] ] }"#,
                #"storyline[0]#footage.connected[0].motion.spans[0][0] (motion sample): missing key "time""#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0], "anchor": [0, 0] } ] ] }"#,
                #"storyline[0]#footage.connected[0].motion.spans[0][0] (motion sample): unknown key "anchor". Allowed: time, position, scale, rotation, quad"#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0, 0] } ] ] }"#,
                "storyline[0]#footage.connected[0].motion.spans[0][0].position (motion sample): expected a list of 2 numbers, found a list of 3"
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, "a"] } ] ] }"#,
                #"storyline[0]#footage.connected[0].motion.spans[0][0].position[1] (motion sample): expected a number, found "a""#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0], "scale": 0 } ] ] }"#,
                "storyline[0]#footage.connected[0].motion.spans[0][0].scale (motion sample): 0 is not above 0"
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0], "rotation": "a" } ] ] }"#,
                #"storyline[0]#footage.connected[0].motion.spans[0][0].rotation (motion sample): expected a number, found "a""#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0], "quad": [[0, 0], [100, 0], [100, 100]] } ] ] }"#,
                "storyline[0]#footage.connected[0].motion.spans[0][0].quad (motion sample): expected a list of four points [x, y] of numbers, found a list of 3"
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0], "quad": \#(square) } ], [ { "time": 1.5, "position": [0, 0], "quad": \#(square) }, { "time": 1.6, "position": [0, 0] } ] ] }"#,
                #"storyline[0]#footage.connected[0].motion.spans[1][1] (motion sample): missing key "quad". The data holds a quad on every sample or on none, and spans[0][0] holds one"#
            ),
            (
                #"{ "time": 1, "spans": [ [ { "time": 1, "position": [0, 0] }, { "time": 1.1, "position": [0, 0], "quad": \#(square) } ] ] }"#,
                "storyline[0]#footage.connected[0].motion.spans[0][1] (motion sample): holds a quad. The data holds a quad on every sample or on none, and spans[0][0] holds none"
            )
        ]
    )
    func refusesMotionObject(
        motion: String,
        message: String
    ) throws {
        // Given
        let document = try document(motion: motion)

        // When, Then
        let error = #expect(throws: DocumentError.self) { try checker.check(document: document) }
        #expect(error?.description == message)
    }

    @Test("the reader takes the time and the spans of motion data, a sample's scale 1 and rotation 0 where it writes none")
    func readsMotionData() throws {
        // Given
        let reader = SequenceReader()

        // When
        let clip = try clip(motion: #"""
            { "time": 1.5, "spans": [ [ { "time": 1.5, "position": [200, 120] } ],
                                      [ { "time": 2, "position": [210, 125], "scale": 1.2, "rotation": -4, "quad": \#(Self.square) } ] ] }
            """#, reader: reader)

        // Then
        #expect(clip.motion == MotionData(time: 1.5, spans: [
            [ClipMotionSample(time: 1.5, position: Point(x: 200, y: 120), scale: 1, rotation: 0)],
            [
                ClipMotionSample(
                    time: 2,
                    position: Point(x: 210, y: 125),
                    scale: 1.2,
                    rotation: -4,
                    quad: Quad(Rectangle(x: 0, y: 0, width: 100, height: 100))
                )
            ]
        ]))
    }

    @Test(
        "motion data whose time names no frame of the motion's media stops, naming the time",
        arguments: [(-0.5, "-0.5"), (4, "4"), (7, "7")]
    )
    func refusesTimeOutside(
        mediaTime: Double,
        written: String
    ) throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try plan(rect(motion: #"{ "time": \#(written), "spans": [ [ { "time": 1, "position": [200, 120] } ] ] }"#))

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == "storyline[0]#footage.connected[0].motion.time (rect): media time \(written) names no frame of the motion's media")
    }

    @Test("motion data whose time names a frame no span covers stops, naming the time, since the motion has no reference frame")
    func refusesUncoveredTime() throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try plan(rect(motion: #"""
            { "time": 1.53, "spans": [ [ { "time": 1, "position": [200, 120] }, { "time": 1.4, "position": [200, 124] } ],
                                       [ { "time": 1.8, "position": [200, 128] } ] ] }
            """#))

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == "storyline[0]#footage.connected[0].motion.time (rect): media time 1.5 names a frame no span covers, so the motion has no reference frame")
    }

    @Test("a connected clip whose instant shows a frame no span covers is visible where its window shows the frames a span covers")
    func followsFromUncoveredInstant() throws {
        // Given
        // The clip's instant 0 shows media time 1, and the span covers the frames from media second 1.4 to 2.
        let sut = ClipMotionPlanner()
        let writer = MotionDataWriter(frameTimes: ["/abs/footage.mp4": Fixture.footageFrameTimes], covered: ["/abs/footage.mp4": 1.4...2])
        let motion = writer.data(Quad(Fixture.sign), in: "/abs/footage.mp4", atMediaTime: 1.5)
        let time = try plan(rect(motion: motion))

        // When
        let plan = try sut.plan(time)

        // Then
        #expect(plan.time.clips[0].visible == TimeRange(start: 0.4, end: 1.1))
        #expect(plan.time.clips[0].uncovered.isEmpty)
        #expect(plan.time.clips[0].instant == 0)
    }

    @Test("motion data of two spans resolves, the frames between them are covered by none, and the clip is left out where they are shown")
    func leavesOutBetweenSpans() throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try plan(rect(motion: #"""
            { "time": 1, "spans": [ [ { "time": 1, "position": [200, 120] }, { "time": 1.1, "position": [202, 120] } ],
                                    [ { "time": 1.4, "position": [204, 120] }, { "time": 1.5, "position": [206, 120] } ] ] }
            """#))

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.clips[0]?.motion)
        #expect(motion.spans.map { $0.samples.map(\.time) } == [[1, 1.1], [1.4, 1.5]])
        #expect(!motion.covers(mediaTime: 1.25))
        #expect(motion.similarity(atMediaTime: 1.25) == motion.similarity(atMediaTime: 1.1))
        #expect(plan.time.clips[0].visible == TimeRange(start: 0, end: 0.6))
        #expect(plan.time.clips[0].uncovered == [TimeRange(start: 0.2, end: 0.4)])
    }

    @Test("motion data gives the motion: each sample at the timestamp of the frame it names, and the reference frame at time")
    func followsMotionData() throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try plan(rect(motion: #"""
            { "time": 1.12, "spans": [ [
                { "time": 1.01, "position": [200, 120] },
                { "time": 1.13, "position": [202, 120], "scale": 2 },
                { "time": 1.2, "position": [204, 121], "rotation": 5 } ] ] }
            """#))

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.clips[0]?.motion)
        #expect(motion.mediaTime == 1.1)
        #expect(motion.reference == ClipMotionSample(time: 1.1, position: Point(x: 202, y: 120), scale: 2))
        #expect(motion.spans[0].samples.map(\.time) == [1, 1.1, 1.2])
        #expect(motion.similarity(atMediaTime: 1.1) == Similarity(from: motion.reference, to: motion.reference))
        // Sequence time 0.3 is the first to show media time 1.3, which no span covers.
        #expect(plan.time.clips[0].visible == TimeRange(start: 0, end: 0.3))
    }

    @Test(
        "motion data whose samples or spans are wrong stops, naming the sample or the span",
        arguments: [
            (
                #"[ [ { "time": 1, "position": [0, 0] }, { "time": 4.2, "position": [0, 0] } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[0][1] (motion sample): the sample's time names no frame of the motion's media"
            ),
            (
                #"[ [ { "time": -0.1, "position": [0, 0] }, { "time": 1, "position": [0, 0] } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[0][0] (motion sample): the sample's time names no frame of the motion's media"
            ),
            (
                #"[ [ { "time": 1.1, "position": [0, 0] }, { "time": 1, "position": [0, 0] } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[0][1] (motion sample): the samples are not in time order"
            ),
            (
                #"[ [ { "time": 1, "position": [0, 0] }, { "time": 1.05, "position": [0, 0] } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[0][1] (motion sample): two samples name one media frame"
            ),
            (
                #"[ [ { "time": 1, "position": [0, 0] }, { "time": 1.3, "position": [0, 0] } ], [ { "time": 1.32, "position": [0, 0] } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[1][0] (motion sample): two samples name one media frame"
            ),
            (
                #"[ [ { "time": 1, "position": [0, 0] }, { "time": 1.3, "position": [0, 0] } ], [ { "time": 1.2, "position": [0, 0] }, { "time": 1.5, "position": [0, 0] } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[1] (span): the span covers a frame the span before it covers"
            ),
            (
                #"[ [ { "time": 1, "position": [0, 0] }, { "time": 1.3, "position": [0, 0] } ], [ { "time": 0.5, "position": [0, 0] }, { "time": 0.7, "position": [0, 0] } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[1] (span): the spans are not in time order"
            ),
            (
                #"[ [ { "time": 1, "position": [0, 0], "quad": \#(square) } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[0][0].quad (rect): the clip has no corner pin, and only a corner pin takes the perspective a quad holds"
            )
        ]
    )
    func refusesMotionData(
        spans: String,
        message: String
    ) throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try plan(rect(motion: #"{ "time": 1, "spans": \#(spans) }"#))

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == message)
    }

    @Test(
        "a quad on a frame a span covers, a sample's or interpolated, that is not strictly convex or is mirrored stops, naming the span and the time",
        arguments: [
            (
                #"[ [ { "time": 1, "position": [50, 50], "quad": \#(square) }, { "time": 1.2, "position": [50, 50], "quad": \#(folding) } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[0] (span): the quad at media time 1.1 is not strictly convex"
            ),
            (
                #"[ [ { "time": 1, "position": [50, 50], "quad": \#(square) } ], [ { "time": 1.5, "position": [50, 50], "quad": \#(square) }, { "time": 1.8, "position": [50, 50], "quad": \#(mirrored) } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[1] (span): the quad at media time 1.7 is mirrored from the quad at the reference frame, media time 1"
            ),
            (
                #"[ [ { "time": 1, "position": [50, 50], "quad": \#(square) } ], [ { "time": 1.5, "position": [50, 50], "quad": \#(mirrored) } ] ]"#,
                "storyline[0]#footage.connected[0].motion.spans[1] (span): the quad at media time 1.5 is mirrored from the quad at the reference frame, media time 1"
            )
        ]
    )
    func refusesQuads(
        spans: String,
        message: String
    ) throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try plan(#"""
            { "kind": "media", "media": "/abs/card.png", "parent": "footage", "at": [1, 3], "width": 300, "cornerPin": \#(Self.square),
              "motion": { "time": 1, "spans": \#(spans) } }
            """#)

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == message)
    }

    @Test("motion data with quads on a clip with a corner pin resolves, each frame's quad interpolated between its samples")
    func takesQuadsOnCornerPin() throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try plan(#"""
            { "kind": "media", "media": "/abs/card.png", "parent": "footage", "at": [1, 3], "width": 300, "cornerPin": \#(Self.square),
              "motion": { "time": 1, "spans": [ [ { "time": 1, "position": [50, 50], "quad": \#(Self.square) },
                                                  { "time": 1.2, "position": [70, 50], "quad": [[40, 0], [140, 0], [140, 100], [40, 100]] } ] ] } }
            """#)

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.clips[0]?.motion)
        let quad = try #require(motion.sample(atMediaTime: 1.1).quad)
        let expected = Quad(Rectangle(x: 20, y: 0, width: 100, height: 100))
        #expect(zip(quad.corners, expected.corners).allSatisfy { abs($0.x - $1.x) < 1e-9 && abs($0.y - $1.y) < 1e-9 })
    }

    // MARK: - Private
    private func document(motion: String) throws -> JSONValue {
        try Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/run.mp4", "connected": [
                { "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [0, 0, 10, 10], "motion": \#(motion) } ] } ] }
            """#)
    }

    private func clip(
        motion: String,
        reader: SequenceReader
    ) throws -> Clip {
        reader.sequence(from: try document(motion: motion)).storyline[0].connected[0]
    }

    private func rect(motion: String) -> String {
        #"{ "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [0, 0, 10, 10], "at": [1, 3], "motion": \#(motion) }"#
    }

    private func plan(_ connected: String) throws -> TimePlan {
        try Fixture.planner.plan(document: Fixture.json(#"""
            { "kind": "sequence", "storyline": [
                { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3, "connected": [ \#(connected) ] } ] }
            """#))
    }
}
