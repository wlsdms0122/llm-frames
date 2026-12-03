//
//  CornerPinTests.swift
//  FramesTests
//
//  Created by JSilver on 11/21/26.
//

import Testing

@testable import Frames

// The storyline is `/abs/footage.mp4`, 1440 by 1080. `/abs/card.png` is 1080 by 1350, so a card 300 wide is 375 high.
@Suite("CornerPin Tests")
struct CornerPinTests {
    // MARK: - Property
    private let sut = Fixture.sequencePlanner
    private static let pin = "[[100, 100], [500, 120], [480, 400], [120, 380]]"
    private static let quad = Quad(
        topLeft: Point(x: 100, y: 100),
        topRight: Point(x: 500, y: 120),
        bottomRight: Point(x: 480, y: 400),
        bottomLeft: Point(x: 120, y: 380)
    )
    private static let points = GeometryQuad(quad)

    // MARK: - Initializer
    // MARK: - Test
    @Test("a corner pin places the clip's box by its four points, so the clip has no anchor point and no position")
    func placesByCornerPin() throws {
        // When
        let geometry = try geometry(of: #"{ "kind": "media", "media": "/abs/card.png", "at": [0, 3], "width": 300, "cornerPin": \#(Self.pin) }"#)

        // Then
        #expect(geometry.placement == .cornerPin(ClipCornerPin(size: Size(width: 300, height: 375), points: .value(Self.points))))
    }

    @Test("a keyframed corner pin keeps its keyframes, in sequence time")
    func keepsKeyframes() throws {
        // Given
        let clip = #"""
            { "kind": "media", "media": "/abs/card.png", "at": [1, 3], "width": 300,
              "keyframes": [ { "at": 1, "cornerPin": \#(Self.pin) }, { "at": 2, "cornerPin": [[0, 0], [10, 0], [10, 10], [0, 10]] } ] }
            """#

        // When
        let geometry = try geometry(of: clip)

        // Then
        guard case let .keyframes(keyframes) = geometry.placement?.cornerPin?.points else {
            Issue.record("expected keyframes")
            return
        }
        #expect(keyframes.keyframes.map(\.at) == [1, 2])
        #expect(keyframes.first.value == Self.points)
    }

    @Test("a title whose style gives a placement is placed by its corner pin, its box its text box")
    func placesTitleByCornerPin() throws {
        // When
        let geometry = try geometry(of: #"{ "kind": "title", "text": "Hello", "style": "subtitle", "at": [0, 3], "cornerPin": \#(Self.pin) }"#)

        // Then
        let size = try #require(geometry.title?.layout.size)
        #expect(geometry.placement?.cornerPin?.size == size)
    }

    @Test("a rect given by its width and height takes its box from them, and a parented clip with a corner pin needs no position")
    func placesParentedRect() throws {
        // When
        let plan = try plan(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "connected": [
              { "id": "card", "kind": "media", "media": "/abs/card.png", "at": [0, 3], "width": 300, "position": [600, 600] },
              { "kind": "rect", "fill": "accent", "width": 40, "height": 20, "at": [0, 3], "parent": "card", "cornerPin": \#(Self.pin) } ] } ] }
            """#)

        // Then
        #expect(plan.clips[1].placement?.cornerPin?.size == Size(width: 40, height: 20))
    }

    @Test(
        "a clip with a corner pin and a key that places it otherwise stops, naming both keys",
        arguments: [
            (#""placement": "top""#, "clips[0]", "placement"),
            (#""position": [10, 10]"#, "clips[0]", "position"),
            (#""anchor": "top-left""#, "clips[0]", "anchor"),
            (#""scale": 2"#, "clips[0]", "scale"),
            (#""rotation": 10"#, "clips[0]", "rotation"),
            (#""keyframes": [ { "at": 0, "opacity": 1 }, { "at": 1, "rotation": 10 } ]"#, "clips[0].keyframes[1]", "rotation")
        ]
    )
    func refusesPlacementKey(
        key: String,
        place: String,
        name: String
    ) throws {
        // Given
        let clip = #"{ "kind": "media", "media": "/abs/card.png", "at": [0, 3], "width": 300, "cornerPin": \#(Self.pin), \#(key) }"#

        // When, Then
        let error = #expect(throws: ResolveError.self) { try geometry(of: clip) }
        #expect(error?.description == #"\#(place).\#(name) (image): a clip placed by "cornerPin" takes no "\#(name)", since its corner pin places it"#)
    }

    @Test(
        "a shape placed by its area takes no corner pin, since its outline is in its space already",
        arguments: [
            (#""cornerPin": PIN"#, "clips[0].cornerPin"),
            (#""keyframes": [ { "at": 0, "cornerPin": PIN } ]"#, "clips[0].keyframes[0].cornerPin")
        ]
    )
    func refusesShapeByArea(
        pin: String,
        place: String
    ) throws {
        // Given
        let clip = #"{ "kind": "rect", "fill": "accent", "area": [0, 0, 10, 10], "at": [0, 3], \#(pin) }"#
            .replacingOccurrences(of: "PIN", with: Self.pin)

        // When, Then
        let error = #expect(throws: ResolveError.self) { try geometry(of: clip) }
        #expect(error?.description == #"\#(place) (rect): a shape placed by its area takes no "cornerPin", since its outline is in its space already"#)
    }

    @Test(
        "a corner pin that is not strictly convex stops, naming its place, and its time for a keyframe",
        arguments: [
            (
                #""cornerPin": [[0, 0], [10, 0], [0, 10], [10, 10]]"#,
                "clips[0].cornerPin (image): the corner pin is not strictly convex, so no homography takes the clip's box to it"
            ),
            (
                #""cornerPin": [[0, 0], [10, 0], [20, 0], [0, 10]]"#,
                "clips[0].cornerPin (image): the corner pin is not strictly convex, so no homography takes the clip's box to it"
            ),
            (
                #""keyframes": [ { "at": 0, "cornerPin": [[0, 0], [10, 0], [10, 10], [0, 10]] }, { "at": 2, "cornerPin": [[0, 0], [10, 0], [10, 10], [10, 10]] } ]"#,
                "clips[0].keyframes[1].cornerPin (image): the corner pin at 2 is not strictly convex, so no homography takes the clip's box to it"
            )
        ]
    )
    func refusesNonConvex(
        pin: String,
        message: String
    ) throws {
        // Given
        let clip = #"{ "kind": "media", "media": "/abs/card.png", "at": [0, 3], "width": 300, \#(pin) }"#

        // When, Then
        let error = #expect(throws: ResolveError.self) { try geometry(of: clip) }
        #expect(error?.description == message)
    }

    @Test("a corner pin that runs counterclockwise is strictly convex, and places a mirrored picture")
    func takesMirroredCornerPin() throws {
        // When
        let geometry = try geometry(of: #"{ "kind": "media", "media": "/abs/card.png", "at": [0, 3], "cornerPin": [[10, 0], [0, 0], [0, 10], [10, 10]] }"#)

        // Then
        #expect(geometry.placement?.cornerPin != nil)
    }

    @Test("a point of a clip area in a corner pin is kept as that clip area, for evaluation to take at each instant")
    func keepsClipAreaPoint() throws {
        // When
        let plan = try plan(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "connected": [
              { "id": "card", "kind": "media", "media": "/abs/card.png", "at": [0, 3], "width": 300, "position": [600, 600] },
              { "kind": "media", "media": "/abs/card.png", "at": [0, 3],
                "cornerPin": [ { "area": { "clip": "card" }, "point": "top-left" }, [500, 120], [480, 400], [120, 380] ] } ] } ] }
            """#)

        // Then
        guard case let .value(points) = plan.clips[1].placement?.cornerPin?.points else {
            Issue.record("expected a static corner pin")
            return
        }
        #expect(points.topLeft.clipArea?.clip == "card")
        #expect(Array(points.corners[1...]) == Array(Self.points.corners[1...]))
    }

    @Test("a storyline clip takes no clip area in its corner pin, since the storyline places it in output pixels")
    func refusesClipAreaOnStoryline() throws {
        // Given
        let document = #"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4",
              "cornerPin": [ { "area": { "clip": "card" }, "point": "top-left" }, [500, 120], [480, 400], [120, 380] ],
              "connected": [ { "id": "card", "kind": "media", "media": "/abs/card.png", "at": [0, 3], "width": 300 } ] } ] }
            """#

        // When, Then
        let error = #expect(throws: ResolveError.self) { try plan(document) }
        #expect(error?.description.hasPrefix("storyline[0].cornerPin[0].area (video):") == true)
    }

    @Test("a storyline clip with a corner pin places its storyline picture's box, the frame, by its four points")
    func placesStorylineByCornerPin() throws {
        // When
        let plan = try plan(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "cornerPin": \#(Self.pin) } ] }"#)

        // Then
        #expect(plan.storyline[0].picture?.placement == .cornerPin(
            ClipCornerPin(size: Size(width: 1440, height: 1080), points: .value(Self.points))
        ))
    }

    @Test(
        "a storyline clip with a corner pin and a key that places it otherwise stops, naming both keys",
        arguments: [
            (#""position": [10, 10]"#, "storyline[0]", "position"),
            (#""anchor": "top-left""#, "storyline[0]", "anchor"),
            (#""scale": 2"#, "storyline[0]", "scale"),
            (#""keyframes": [ { "at": 0, "opacity": 1 }, { "at": 1, "rotation": 10 } ]"#, "storyline[0].keyframes[1]", "rotation")
        ]
    )
    func refusesStorylinePlacementKey(
        key: String,
        place: String,
        name: String
    ) throws {
        // Given
        let document = #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "cornerPin": \#(Self.pin), \#(key) } ] }"#

        // When, Then
        let error = #expect(throws: ResolveError.self) { try plan(document) }
        #expect(error?.description == #"\#(place).\#(name) (video): a clip placed by "cornerPin" takes no "\#(name)", since its corner pin places it"#)
    }

    @Test("a storyline clip's corner pin that is not strictly convex stops, naming its place")
    func refusesStorylineNonConvex() throws {
        // Given
        let document = #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "cornerPin": [[0, 0], [10, 0], [0, 10], [10, 10]] } ] }"#

        // When, Then
        let error = #expect(throws: ResolveError.self) { try plan(document) }
        #expect(error?.description == "storyline[0].cornerPin (video): the corner pin is not strictly convex, so no homography takes the clip's box to it")
    }

    @Test("a storyline clip with a corner pin has no parent's media for a motion to lie on, so motion stops, naming the corner pin")
    func refusesMotionOnStorylineCornerPin() throws {
        // Given
        let motion = Fixture.heldMotion.withQuads().data(Self.quad, in: "/abs/footage.mp4", atMediaTime: 0)
        let document = #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "cornerPin": \#(Self.pin), "motion": \#(motion) } ] }"#

        // When, Then
        let error = #expect(throws: ResolveError.self) { try plan(document) }
        #expect(error?.description == #"storyline[0].cornerPin (video): a storyline clip with a corner pin is placed in the frame, which has no media for a motion to lie on, so it takes no "motion""#)
    }

    @Test("a clip with a corner pin follows its motion data on its parent's media, its own video included")
    func followsCornerPinInParent() throws {
        // Given
        let motionData = [ClipMotionSample(time: 0, quad: Self.quad), ClipMotionSample(time: 3.9, quad: Self.quad)].motionData(time: 0)
        let document = #"""
            { "kind": "sequence", "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "connected": [
                { "kind": "media", "media": "/abs/short.mp4", "parent": "footage", "at": [0, 3], "width": 300, "cornerPin": \#(Self.pin),
                  "motion": \#(motionData) } ] } ] }
            """#

        // When
        let plan = try plan(document)

        // Then
        let motion = try #require(plan.clips[0].motion)
        #expect(motion.file.path == "/abs/footage.mp4")
        #expect(motion.motion.hasQuads)
        #expect(motion.motion.reference.quad == Self.quad)
        #expect(motion.motion.mediaTime == 0)
    }

    @Test("a clip parented to a clip with a corner pin has no media for a motion to lie on, since its parent gives the space its corner pin is written in")
    func refusesMotionUnderPinnedParent() throws {
        // Given
        let motion = Fixture.heldMotion.data(Quad(Rectangle(x: 0, y: 0, width: 100, height: 100)), in: "/abs/short.mp4", atMediaTime: 0)
        let document = #"""
            { "kind": "sequence", "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "connected": [
                { "id": "card", "kind": "media", "media": "/abs/short.mp4", "parent": "footage", "at": [0, 3], "width": 300, "cornerPin": \#(Self.pin) },
                { "kind": "rect", "stroke": { "width": 8 }, "parent": "card", "area": [0, 0, 10, 10], "at": [0, 3], "motion": \#(motion) } ] } ] }
            """#

        // When, Then
        let error = #expect(throws: ResolveError.self) { try plan(document) }
        #expect(error?.description == "storyline[0]#footage.connected[1].motion (rect): a motion lies on the video or image sequence of the clip or of its parent, and there is none here")
    }

    @Test("a corner pin keyframe of a clip with motion that would come back through the horizon of the inverse homography stops, naming the keyframe")
    func refusesKeyframeBeyondHorizon() throws {
        // Given
        // From media second 0.1 the plane [0, 0, 100, 100] is seen as a trapezoid whose left and right edges meet at
        // (50, 62.5) and whose top and bottom stay level, so the horizon of the inverse homography is the line y = 62.5.
        let reference = Quad(Rectangle(x: 0, y: 0, width: 100, height: 100))
        let far = Quad(topLeft: Point(x: 0, y: 0), topRight: Point(x: 100, y: 0), bottomRight: Point(x: 60, y: 50), bottomLeft: Point(x: 40, y: 50))
        let quads = [(0.0, reference)] + (1...10).map { (Double($0) / 10, far) }
        let motion = quads.map { ClipMotionSample(time: $0.0, quad: $0.1) }.motionData(time: 0)
        let document = { (far: String) in #"""
            { "kind": "sequence", "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "out": 1, "connected": [
                { "kind": "media", "media": "/abs/card.png", "parent": "footage", "at": [0, 1], "width": 300, "motion": \#(motion),
                  "keyframes": [ { "at": 0, "cornerPin": [[0, 0], [100, 0], [100, 100], [0, 100]] },
                                 { "at": 0.5, "cornerPin": \#(far) } ] } ] } ] }
            """# }

        // When
        let plan = try sut.plan(Fixture.planner.plan(document: Fixture.json(document("[[10, 10], [90, 10], [90, 40], [10, 40]]"))))

        // Then
        #expect(plan.clips[0].placement?.cornerPin != nil)
        let error = #expect(throws: ResolveError.self) {
            try sut.plan(Fixture.planner.plan(document: Fixture.json(document("[[10, 10], [90, 10], [90, 70], [10, 70]]"))))
        }
        #expect(error?.description == "storyline[0]#footage.connected[0].keyframes[1].cornerPin (image): the corner pin at 0.5, brought back through the inverse of the motion's homography there, does not lie wholly in front of its horizon or is not strictly convex")
    }

    @Test("a corner pin keyframe of a clip with motion that holds a clip area brings back its other corners, and one that would come back through the horizon of the inverse homography stops, naming the keyframe")
    func refusesClipAreaKeyframeBeyondHorizon() throws {
        // Given
        // As above, from media second 0.1 the horizon of the inverse homography is the line y = 62.5. The bottom right
        // corner is the clip area of "bar", on the reference frame already, so only the other three are brought back.
        let reference = Quad(Rectangle(x: 0, y: 0, width: 100, height: 100))
        let far = Quad(topLeft: Point(x: 0, y: 0), topRight: Point(x: 100, y: 0), bottomRight: Point(x: 60, y: 50), bottomLeft: Point(x: 40, y: 50))
        let quads = [(0.0, reference)] + (1...10).map { (Double($0) / 10, far) }
        let motion = quads.map { ClipMotionSample(time: $0.0, quad: $0.1) }.motionData(time: 0)
        let document = { (bottom: Double) in #"""
            { "kind": "sequence", "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "out": 1, "connected": [
                { "kind": "media", "media": "/abs/card.png", "parent": "footage", "at": [0, 1], "width": 300, "motion": \#(motion),
                  "keyframes": [ { "at": 0, "cornerPin": [[0, 0], [100, 0], [100, 100], [0, 100]] },
                                 { "at": 0.5, "cornerPin": [[10, 10], [90, 10], { "area": { "clip": "bar" }, "point": "bottom-right" }, [10, \#(bottom)]] } ] },
                { "id": "bar", "kind": "rect", "fill": "accent", "area": [20, 20, 60, 30], "parent": "footage", "at": [0, 1] } ] } ] }
            """# }

        // When
        let plan = try sut.plan(Fixture.planner.plan(document: Fixture.json(document(40))))

        // Then
        #expect(plan.clips[0].placement?.cornerPin != nil)
        let error = #expect(throws: ResolveError.self) {
            try sut.plan(Fixture.planner.plan(document: Fixture.json(document(70))))
        }
        #expect(error?.description == "storyline[0]#footage.connected[0].keyframes[1].cornerPin (image): the corner pin at 0.5, brought back through the inverse of the motion's homography there, does not lie wholly in front of its horizon or is not strictly convex")
    }

    @Test("a corner pin keyframe of a clip with motion at a time whose media frame no span covers is brought back through the last covered frame, and stops past that inverse homography's horizon")
    func refusesUncoveredKeyframeBeyondHorizon() throws {
        // Given
        // As above, from media second 0.1 the horizon of the inverse homography is the line y = 62.5. The span ends at
        // media second 0.5, so the keyframe at 0.8 is brought back through the frame at 0.5.
        let reference = Quad(Rectangle(x: 0, y: 0, width: 100, height: 100))
        let far = Quad(topLeft: Point(x: 0, y: 0), topRight: Point(x: 100, y: 0), bottomRight: Point(x: 60, y: 50), bottomLeft: Point(x: 40, y: 50))
        let quads = [(0.0, reference)] + (1...5).map { (Double($0) / 10, far) }
        let motion = quads.map { ClipMotionSample(time: $0.0, quad: $0.1) }.motionData(time: 0)
        let document = { (bottom: Double) in #"""
            { "kind": "sequence", "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "out": 1, "connected": [
                { "kind": "media", "media": "/abs/card.png", "parent": "footage", "at": [0, 1], "width": 300, "motion": \#(motion),
                  "keyframes": [ { "at": 0, "cornerPin": [[0, 0], [100, 0], [100, 100], [0, 100]] },
                                 { "at": 0.8, "cornerPin": [[10, 10], [90, 10], [90, \#(bottom)], [10, \#(bottom)]] } ] } ] } ] }
            """# }

        // When
        let plan = try sut.plan(Fixture.planner.plan(document: Fixture.json(document(40))))

        // Then
        #expect(plan.clips[0].placement?.cornerPin != nil)
        let error = #expect(throws: ResolveError.self) {
            try sut.plan(Fixture.planner.plan(document: Fixture.json(document(70))))
        }
        #expect(error?.description == "storyline[0]#footage.connected[0].keyframes[1].cornerPin (image): the corner pin at 0.8, brought back through the inverse of the motion's homography there, does not lie wholly in front of its horizon or is not strictly convex")
    }

    // MARK: - Private
    private func geometry(of clip: String) throws -> ClipGeometry {
        try plan(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4" } ], "clips": [ \#(clip) ] }"#).clips[0]
    }

    private func plan(_ document: String) throws -> SequencePlan {
        try sut.plan(Fixture.planner.plan(document: Fixture.json(document)))
    }
}
