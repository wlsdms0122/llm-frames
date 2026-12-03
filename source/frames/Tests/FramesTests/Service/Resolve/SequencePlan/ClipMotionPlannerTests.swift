//
//  ClipMotionPlannerTests.swift
//  FramesTests
//
//  Created by JSilver on 11/16/26.
//

import Testing

@testable import Frames

// `/abs/footage.mp4` has a frame every 0.1 media seconds. Its storyline clip plays media [1, 3) over the edit range
// [0, 2). The motion data moves the thing 10 pixels down per media second.
@Suite("ClipMotionPlanner Tests")
struct ClipMotionPlannerTests {
    // MARK: - Property
    // Motion data of one sample, which none of these clips reaches, since each has no media for a motion to lie on.
    private static let motion = #"{ "time": 1, "spans": [ [ { "time": 1, "position": [200, 120] } ] ] }"#

    private static let withoutMedia: [(String, String)] = [
        (
            #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4" } ], "clips": [ { "kind": "rect", "stroke": { "width": 8 }, "area": [0, 0, 10, 10], "at": [0, 1], "motion": \#(motion) } ] }"#,
            "clips[0].motion (rect): a motion lies on the video or image sequence of the clip or of its parent, and there is none here"
        ),
        (
            #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "connected": [ { "kind": "title", "text": "a", "style": "title", "at": [0, 1], "motion": \#(motion) } ] } ] }"#,
            "storyline[0].connected[0].motion (title): a motion lies on the video or image sequence of the clip or of its parent, and there is none here"
        ),
        (
            #"{ "kind": "sequence", "storyline": [ { "id": "page", "kind": "media", "media": "/abs/page.png", "duration": 2, "connected": [ { "kind": "rect", "stroke": { "width": 8 }, "area": [100, 100, 200, 40], "parent": "page", "motion": \#(motion) } ] } ] }"#,
            "storyline[0]#page.connected[0].motion (rect): a motion lies on the video or image sequence of the clip or of its parent, and there is none here"
        ),
        (
            ##"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": { "kind": "sequence", "storyline": [ { "kind": "solid", "color": "#000000", "duration": 2 } ] }, "motion": \##(motion) } ] }"##,
            "storyline[0].motion (compound): a motion lies on the video or image sequence of the clip or of its parent, and there is none here"
        ),
        (
            #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4" } ], "clips": [ { "id": "card", "kind": "media", "media": "/abs/page.png", "at": [0, 1], "width": 300 }, { "kind": "rect", "stroke": { "width": 8 }, "area": [0, 0, 10, 10], "at": [0, 1], "parent": "card", "motion": \#(motion) } ] }"#,
            "clips[1].motion (rect): a motion lies on the video or image sequence of the clip or of its parent, and there is none here"
        )
    ]

    private let total = Rectangle(x: 100, y: 100, width: 200, height: 40)


    // MARK: - Initializer
    // MARK: - Test
    @Test("a storyline clip follows its motion data from the frame its time names over every frame it draws")
    func followsStorylineMotion() throws {
        // Given
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1, over: 1...3)
        let time = try plan(storyline: #""motion": \#(motionData)"#)

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.storyline[0])
        #expect(motion.reference.position == total.center)
        #expect(motion.mediaTime == 1)
        #expect(motion.spans.count == 1)
        #expect(motion.spans[0].start == 1)
        #expect(motion.spans[0].end == 3)
        #expect(motion.spans[0].samples.count == 21)
        #expect(motion.similarity(atMediaTime: 2) == Similarity(
            from: motion.reference,
            to: ClipMotionSample(time: 2, position: Point(x: total.center.x, y: total.center.y + 10))
        ))
    }

    @Test("a storyline clip whose edit range shows a frame past its span stops, naming where no span covers")
    func refusesUncoveredStorylineEnd() throws {
        // Given
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1, covered: 0...2.4, over: 1...3)
        let time = try plan(storyline: #""motion": \#(motionData)"#)

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == #"""
            storyline[0]#footage.motion (video): no span covers the frames shown over [1.5, 2) inside the edit range [0, 2)
            """#)
    }

    @Test("a storyline clip whose edit range shows a frame between two spans stops, naming where no span covers")
    func refusesStorylineFramesBetweenSpans() throws {
        // Given
        // The edit range shows media [1, 3), and no span covers the frames at 1.6 and 1.7, shown over [0.6, 0.8).
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1, spans: [(10...15).map { Double($0) / 10 }, (18...30).map { Double($0) / 10 }])
        let time = try plan(storyline: #""motion": \#(motionData)"#)

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == #"""
            storyline[0]#footage.motion (video): no span covers the frames shown over [0.6, 0.8) inside the edit range [0, 2)
            """#)
    }

    @Test("a storyline clip whose span ends inside a handle holds the motion of the last covered frame there")
    func holdsInHandle() throws {
        // Given
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1, covered: 0...3)
        let time = try Fixture.planner.plan(document: Fixture.json(#"""
            { "kind": "sequence", "storyline": [
                { "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3, "motion": \#(motionData) },
                { "kind": "solid", "color": "#000000", "duration": 2, "transition": { "preset": "frames/flash", "seconds": 1 } } ] }
            """#))

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.storyline[0])
        #expect(time.storyline[0].drawn.end > time.storyline[0].edit.end)
        #expect(motion.spans[0].end == 3)
        #expect(!motion.covers(mediaTime: 3.4))
        #expect(motion.similarity(atMediaTime: 3.4) == motion.similarity(atMediaTime: 3))
    }

    @Test("a reversed storyline clip has its motion over the lowest to the highest media time it shows")
    func followsReversedClip() throws {
        // Given
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 3, over: 1...3)
        let reverse = #""keyframes": [ { "at": 1, "timeRemap": 3 }, { "at": 3, "timeRemap": 1 } ]"#
        let time = try plan(storyline: #""motion": \#(motionData), \#(reverse)"#)

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.storyline[0])
        #expect(motion.mediaTime == 3)
        #expect(motion.spans[0].start == 1)
        #expect(motion.spans[0].end == 3)
        #expect(motion.spans[0].samples.count == 21)
    }

    @Test("a clip under a reversed storyline clip is visible on the frames that show a media frame a span covers")
    func narrowsUnderReversedClip() throws {
        // Given
        // The media time is 3 - s at sequence time s, and the span covers media second 2 to 3. At 24 fps frame 24
        // shows media second 2 and frame 25 the frame at 1.9.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 3, covered: 2...3)
        let time = try plan(
            storyline: #""keyframes": [ { "at": 1, "timeRemap": 3 }, { "at": 3, "timeRemap": 1 } ]"#,
            connected: #"""
                { "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [100, 100, 200, 40], "motion": \#(motionData) }
                """#
        )

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.clips[0]?.motion)
        #expect(motion.mediaTime == 3)
        #expect(motion.spans[0].samples.map(\.time) == (20...30).map { Double($0) / 10 })
        #expect(time.fps == 24)
        #expect(plan.time.clips[0].visible == TimeRange(start: 0, end: 25.0 / 24))
    }

    @Test("a clip that starts after its remapped storyline clip has its motion from its own instant")
    func followsFromConnectedInstantUnderRemap() throws {
        // Given
        // The media time is 1 + s at sequence time s, and the span covers media second 1.5 on, so the storyline
        // clip's first frame shows a frame no span covers and the connected clip's first frame one a span covers.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1.5, covered: 1.5...3)
        let time = try plan(
            storyline: #""keyframes": [ { "at": 1, "timeRemap": 1 }, { "at": 3, "timeRemap": 3 } ]"#,
            connected: #"""
                { "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [100, 100, 200, 40], "at": [1.5, 2.5], "motion": \#(motionData) }
                """#
        )

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.clips[0]?.motion)
        #expect(motion.mediaTime == 1.5)
        #expect(motion.spans[0].start == 1.5)
        #expect(plan.time.clips[0].visible == TimeRange(start: 0.5, end: 1.5))
    }

    @Test("a clip whose window shows no frame a span covers stops as never visible")
    func refusesWindowNeverCovered() throws {
        // Given
        // The clip shows media [1.5, 2.5), and the span covers media second 2.8 to 3.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 2.8, covered: 2.8...3)
        let time = try plan(connected: #"""
            { "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [100, 100, 200, 40], "at": [1.5, 2.5], "motion": \#(motionData) }
            """#)

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == #"""
            storyline[0]#footage.connected[0] (rect): never visible, since no span of its motion covers a frame of its \#
            visible range [0.5, 1.5)
            """#)
    }

    @Test("a clip under a remapped storyline clip is left out on the frames of the output that show a frame between two spans")
    func leavesOutUnderRemap() throws {
        // Given
        // The media time is 1 + s at sequence time s, and no span covers the frames at 2 and 2.1. At 24 fps frame 24
        // is the first to show media second 2, and frame 29 the first to show the frame at 2.2.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1.5, spans: [(15...19).map { Double($0) / 10 }, (22...30).map { Double($0) / 10 }])
        let time = try plan(
            storyline: #""keyframes": [ { "at": 1, "timeRemap": 1 }, { "at": 3, "timeRemap": 3 } ]"#,
            connected: #"""
                { "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [100, 100, 200, 40], "at": [1.5, 2.5], "motion": \#(motionData) }
                """#
        )

        // When
        let plan = try sut.plan(time)

        // Then
        #expect(plan.time.clips[0].visible == TimeRange(start: 0.5, end: 1.5))
        #expect(plan.time.clips[0].uncovered == [TimeRange(start: 1, end: 29.0 / 24)])
    }

    @Test("a clip under a held storyline clip is visible while the frame held is one a span covers")
    func followsHeldClip() throws {
        // Given
        // The storyline clip holds media second 1.5 over its edit range, and the span covers media second 1.4 to 1.6.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1.5, covered: 1.4...1.6)
        let time = try plan(
            storyline: #""keyframes": [ { "at": 1, "timeRemap": 1.5 }, { "at": 3, "timeRemap": 1.5 } ]"#,
            connected: #"""
                { "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [100, 100, 200, 40], "motion": \#(motionData) }
                """#
        )

        // When
        let plan = try sut.plan(time)

        // Then
        #expect(plan.time.clips[0].visible == TimeRange(start: 0, end: 2))
        #expect(plan.time.clips[0].uncovered.isEmpty)
    }

    @Test("a clip parented to its storyline clip has its motion on that clip's media from its instant, and is visible only where a span covers")
    func narrowsConnectedWindow() throws {
        // Given
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1.5, covered: 0...1.9, over: 1...3)
        let time = try plan(connected: #"{ "kind": "rect", "stroke": { "width": 8 }, "parent": "footage", "area": [100, 100, 200, 40], "at": [1.5, 2.5], "motion": \#(motionData) }"#)

        // When
        let plan = try sut.plan(time)

        // Then
        let motion = try #require(plan.clips[0]?.motion)
        #expect(motion.reference.position == total.center)
        #expect(motion.mediaTime == 1.5)
        #expect(motion.spans[0].start == 1)
        #expect(plan.time.clips[0].visible == TimeRange(start: 0.5, end: 1))
        #expect(plan.time.clips[0].window == time.clips[0].window)
    }

    @Test("a clip parented to a media clip has its motion on that clip's media through its clock, and is visible only where a span covers")
    func followsMediaClipParent() throws {
        // Given
        // The card plays the footage from media time 0.5 at sequence time 0.5, so it shows media time t at t.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 1, covered: 0...1.3, over: 1...2)
        let time = try Fixture.planner.plan(document: Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3 } ], "clips": [
                { "id": "card", "kind": "media", "media": "/abs/footage.mp4", "in": 0.5, "at": [0.5, 2], "width": 300 },
                { "kind": "rect", "stroke": { "width": 8 }, "parent": "card", "area": [100, 100, 200, 40], "at": [1, 1.5],
                  "motion": \#(motionData) } ] }
            """#))

        // When
        let plan = try sut.plan(time)

        // Then
        let timed = try #require(plan.clips[1])
        #expect(timed.file.path == "/abs/footage.mp4")
        #expect(timed.clock == time.clips[0].mediaClock)
        #expect(timed.motion.reference.position == total.center)
        #expect(timed.motion.mediaTime == 1)
        #expect(timed.motion.spans[0].samples.map(\.time) == [1, 1.1, 1.2, 1.3])
        // At 24 fps the frame at 34 / 24 is the first to show media time 1.4, which no span covers.
        #expect(plan.time.clips[1].visible == TimeRange(start: 1, end: 34.0 / 24))
    }

    @Test("a media clip of video has its motion on its own media through its own clock, and is visible only where a span covers")
    func followsOwnMedia() throws {
        // Given
        // The clip plays the footage from media time 0.5 at sequence time 0.5, so it shows media time t at t, and it
        // has no parent.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 0.5, covered: 0...1.3, over: 0.5...2)
        let time = try Fixture.planner.plan(document: Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3 } ], "clips": [
                { "kind": "media", "media": "/abs/footage.mp4", "in": 0.5, "at": [0.5, 2], "width": 300, "motion": \#(motionData) } ] }
            """#))

        // When
        let plan = try sut.plan(time)

        // Then
        let timed = try #require(plan.clips[0])
        #expect(timed.file.path == "/abs/footage.mp4")
        #expect(timed.clock == time.clips[0].mediaClock)
        #expect(timed.motion.reference.position == total.center)
        #expect(timed.motion.mediaTime == 0.5)
        #expect(timed.motion.spans[0].samples.map(\.time) == [0.5, 0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.3])
        // At 24 fps the frame at 34 / 24 is the first to show media time 1.4, which no span covers.
        #expect(plan.time.clips[0].visible == TimeRange(start: 0.5, end: 34.0 / 24))
    }

    @Test("a media clip of video parented to a storyline clip has its motion on its own media on its own clock, not its parent's")
    func followsOwnMediaUnderParent() throws {
        // Given
        // The footage shows media time 1.5 at sequence time 0.5, and the clip, from its `in` 0.2 there, 0.2.
        let sut = ClipMotionPlanner()
        let motionData = data(atMediaTime: 0.2)
        let time = try plan(connected: #"""
            { "kind": "media", "media": "/abs/footage.mp4", "parent": "footage", "position": [0, 0], "in": 0.2, "at": [1.5, 2.5], "motion": \#(motionData) }
            """#)

        // When
        let plan = try sut.plan(time)

        // Then
        let timed = try #require(plan.clips[0])
        let clock = try #require(time.clips[0].mediaClock)
        #expect(timed.clock == clock)
        #expect(clock.mediaTime(atSequenceTime: time.clips[0].instant) == 0.2)
        #expect(timed.motion.mediaTime == 0.2)
    }

    @Test(
        "motion stops where there is no video or image sequence for it to lie on",
        arguments: withoutMedia
    )
    func refusesWithoutMedia(
        document: String,
        message: String
    ) throws {
        // Given
        let sut = ClipMotionPlanner()
        let time = try Fixture.planner.plan(document: Fixture.json(document))

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.plan(time) }
        #expect(error?.description == message)
    }

    // MARK: - Private
    // The motion data of `total` with a span of samples on each list of `spans`, moved 10 pixels down per media second
    // from the frame at `time`.
    private func data(
        atMediaTime time: Double,
        spans: [[Double]]
    ) -> String {
        spans.map { frames in
            frames.map { frame in
                ClipMotionSample(time: frame, position: Point(x: total.center.x, y: total.center.y + 10 * (frame - time)))
            }
        }
        .motionData(time: time)
    }

    // The motion data of `total` moved 10 pixels down per media second from the frame at `time`, whose `time` it names.
    private func data(
        atMediaTime time: Double,
        covered: ClosedRange<Double>? = nil,
        over range: ClosedRange<Double> = -Double.infinity...Double.infinity
    ) -> String {
        MotionDataWriter(
            frameTimes: ["/abs/footage.mp4": Fixture.footageFrameTimes],
            covered: covered.map { ["/abs/footage.mp4": $0] } ?? [:],
            drift: Point(x: 0, y: 10)
        )
        .data(Quad(total), in: "/abs/footage.mp4", atMediaTime: time, over: range)
    }

    private func plan(
        storyline keys: String = "",
        connected: String? = nil
    ) throws -> TimePlan {
        let clips = connected.map { #", "connected": [ \#($0) ]"# } ?? ""
        let separator = keys.isEmpty ? "" : ", "
        return try Fixture.planner.plan(document: Fixture.json(#"""
            { "kind": "sequence", "storyline": [
                { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3\#(separator)\#(keys)\#(clips) } ] }
            """#))
    }
}
