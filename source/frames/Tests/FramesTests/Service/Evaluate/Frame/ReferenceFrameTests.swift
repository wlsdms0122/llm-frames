//
//  ReferenceFrameTests.swift
//  FramesTests
//
//  Created by JSilver on 11/21/26.
//

import Testing

@testable import Frames

// `/abs/footage.mp4` has a frame every 0.1 media seconds. Its storyline clip plays media [1, 3) over the edit range
// [0, 2), and a connected clip's `at` is in that media time, so at sequence time t it shows media time t + 1: the
// instant 0 shows media 1, and time 0.5 shows media 1.5, the frame the motion data's time 1.5 names. The motion data
// moves the thing 10 pixels down per media second from the frame its time names, so the motion at media 1 moves 5
// pixels up.
@Suite("ReferenceFrame Tests")
struct ReferenceFrameTests {
    // MARK: - Property
    private let sut = Evaluator()
    private let writer = MotionDataWriter(frameTimes: ["/abs/footage.mp4": Fixture.footageFrameTimes], drift: Point(x: 0, y: 10))
    private var motion: String {
        writer.data(Quad(Rectangle(x: 100, y: 100, width: 200, height: 40)), in: "/abs/footage.mp4", atMediaTime: 1.5)
    }

    // MARK: - Initializer
    // MARK: - Test
    @Test("a static area written as numbers under a motion's time is true on the frame the time names and is written as its value")
    func keepsWrittenStaticOnReferenceFrame() throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "moving", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion) },
            { "id": "still", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3] }
            """#)

        // When
        let text = ResolvedDocumentWriter().write(sequence)
        let read = try ResolvedDocumentReader().read(text)
        let onReferenceFrame = try boxes(in: sut.displayList(of: read, at: 0.5))
        let atInstant = try boxes(in: sut.displayList(of: read, at: 0))

        // Then
        #expect(read == sequence)
        #expect(text.contains(#""area": [100, 100, 200, 40]"#))
        #expect(onReferenceFrame.moving == onReferenceFrame.still)
        #expect(abs(atInstant.moving.y - (atInstant.still.y - 5 * atInstant.scale)) < 1e-9)
        #expect(atInstant.moving.x == atInstant.still.x)
    }

    @Test("the keyframes of an area with a motion are brought back through the motion at their own times, where a static area is true on the reference frame")
    func bringsKeyframedAreaBack() throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "static", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion) },
            { "id": "keyed", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "at": [1, 3], "motion": \#(motion),
              "keyframes": [ { "at": 1, "area": [100, 100, 200, 40] }, { "at": 2, "area": [100, 100, 200, 40] } ] },
            { "id": "still", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3] }
            """#)

        // When
        let read = try ResolvedDocumentReader().read(ResolvedDocumentWriter().write(sequence))
        let lists = [0, 0.5, 1].map { time in sut.displayList(of: read, at: time) }

        // Then
        #expect(read == sequence)
        #expect(area(of: "static", in: read) == .onReferenceFrame(.rectangle(Rectangle(x: 100, y: 100, width: 200, height: 40))))
        #expect(area(of: "keyed", in: read)?.keyframeTimes == [0, 1])
        // Each keyframe is drawn where it is written at its own time, and the static area only on the reference frame,
        // media 1.5, five pixels below where it is drawn at media 1 and five above where it is drawn at media 2.
        for (list, offset) in zip(lists, [-5.0, 0, 5]) {
            let still = try rectangle(of: "still", in: list)
            let scale = try #require(list.items.first { $0.origin?.id == "still" }).transform.d
            #expect(isClose(try rectangle(of: "keyed", in: list), still))
            #expect(abs(try rectangle(of: "static", in: list).y - (still.y + offset * scale)) < 1e-9)
        }
    }

    @Test("a mask with keyframes keeps each geometry leaf written without keyframes true on the reference frame, and a leaf one keyframe writes at its time")
    func keepsStaticMaskLeavesOnReferenceFrame() throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "moving", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3], "motion": \#(motion),
              "mask": [ { "kind": "rect", "area": [110, 110, 50, 20] } ], "keyframes": [ { "at": 1, "mask": [ { "radius": 4 } ] } ] },
            { "id": "still", "kind": "rect", "fill": "#FFFFFF", "parent": "footage", "area": [100, 100, 200, 40], "at": [1, 3] }
            """#)

        // When
        let read = try ResolvedDocumentReader().read(ResolvedDocumentWriter().write(sequence))

        // Then
        let clip = try #require(read.clips.first { $0.id == "moving" })
        guard case let .rect(.area(area), radius) = clip.composite?.mask?.first?.geometry else {
            Issue.record("the moving clip's mask is not a rect placed by its area")
            return
        }
        #expect(read == sequence)
        #expect(area == .onReferenceFrame(.rectangle(Rectangle(x: 110, y: 110, width: 50, height: 20))))
        #expect(radius.keyframeTimes.count == 1)
    }

    @Test("a path with a motion keeps each vertex leaf written without keyframes true on the reference frame, a point on an area included, and a keyframed tangent at its keyframes")
    func keepsStaticPathLeavesOnReferenceFrame() throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "moving", "kind": "path", "stroke": { "width": 4 }, "parent": "footage", "at": [1, 3], "motion": \#(motion),
              "points": [[100, 100], { "vertex": [300, 100], "inTangent": [0, 20] }, { "vertex": { "area": [100, 100, 200, 40], "point": "left" } }],
              "keyframes": [ { "at": 1, "points": [{ "outTangent": [10, 0] }, {}, {}] }, { "at": 2, "points": [{ "outTangent": [20, 0] }, {}, {}] } ] }
            """#)

        // When
        let read = try ResolvedDocumentReader().read(ResolvedDocumentWriter().write(sequence))

        // Then
        let clip = try #require(read.clips.first { $0.id == "moving" })
        guard case let .picture(.shape(shape), _, _) = clip.content, case let .points(vertices, _, _) = shape.geometry else {
            Issue.record("the moving clip is a path")
            return
        }
        #expect(read == sequence)
        #expect(vertices[0].vertex == .onReferenceFrame(.point(Point(x: 100, y: 100))))
        #expect(vertices[0].inTangent == .onReferenceFrame(Point(x: 0, y: 0)))
        #expect(vertices[0].outTangent.keyframeTimes.count == 2)
        #expect(vertices[1].inTangent == .onReferenceFrame(Point(x: 0, y: 20)))
        #expect(vertices[2].vertex == .onReferenceFrame(.point(Point(x: 100, y: 120))))
        #expect(vertices[2].outTangent == .onReferenceFrame(Point(x: 0, y: 0)))
    }

    @Test("a corner pin with a motion whose every quad is a similarity image of the reference frame's is drawn as written, inside the motion")
    func drawsMovingCornerPinAsWritten() throws {
        // Given
        let pin = Quad(
            topLeft: Point(x: 100, y: 100),
            topRight: Point(x: 500, y: 120),
            bottomRight: Point(x: 480, y: 400),
            bottomLeft: Point(x: 120, y: 380)
        )
        let motion = writer.withQuads().data(pin, in: "/abs/footage.mp4", atMediaTime: 1)
        let sequence = try resolved(#"""
            { "id": "moving", "kind": "media", "media": "/abs/card.png", "width": 300, "parent": "footage", "at": [1, 3], "cornerPin": [[100, 100], [500, 120], [480, 400], [120, 380]], "motion": \#(motion) },
            { "id": "still", "kind": "media", "media": "/abs/card.png", "width": 300, "parent": "footage", "at": [1, 3], "cornerPin": [[100, 100], [500, 120], [480, 400], [120, 380]] }
            """#)

        // When
        let list = sut.displayList(of: sequence, at: 0.5)

        // Then
        // The reference frame is media 1, the one the instant shows, and at media 1.5 the thing has moved 5 pixels down.
        let moving = try #require(list.items.first { $0.origin?.id == "moving" })
        let still = try #require(list.items.first { $0.origin?.id == "still" })
        guard case let .picture(movingPicture) = moving.content, case let .picture(stillPicture) = still.content else {
            Issue.record("a group is not a picture")
            return
        }
        let movingPin = try #require(movingPicture.cornerPin)
        let stillPin = try #require(stillPicture.cornerPin)
        #expect(zip(movingPin.corners, stillPin.corners).allSatisfy { abs($0.x - $1.x) < 1e-9 && abs($0.y - $1.y) < 1e-9 })
        #expect(moving.transform.tx == still.transform.tx)
        #expect(abs(moving.transform.ty - (still.transform.ty + 5 * still.transform.d)) < 1e-9)
    }

    // MARK: - Private
    private func resolved(_ connected: String) throws -> ResolvedSequence {
        let document = #"""
            { "kind": "sequence", "storyline": [
                { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3, "connected": [ \#(connected) ] } ] }
            """#

        return try ResolvedSequence(plan: Fixture.documentPlanner.plan(Fixture.json(document)), hashes: FileHashTable())
    }

    // The rectangle of each clip's path carried by its item's transform to output pixels, and the vertical scale of
    // the still clip's transform, which is its parent's.
    private func boxes(in list: DisplayList) throws -> (moving: Rectangle, still: Rectangle, scale: Double) {
        let still = try #require(list.items.first { $0.origin?.id == "still" })

        return (try rectangle(of: "moving", in: list), try rectangle(of: "still", in: list), still.transform.d)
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

    private func isClose(
        _ rectangle: Rectangle,
        _ other: Rectangle
    ) -> Bool {
        [rectangle.x - other.x, rectangle.y - other.y, rectangle.width - other.width, rectangle.height - other.height]
            .allSatisfy { abs($0) < 1e-9 }
    }

    // The area of a shape placed by its area in a resolved sequence, nil for any other clip.
    private func area(
        of id: String,
        in sequence: ResolvedSequence
    ) -> CarriedValue<GeometryArea>? {
        guard let clip = sequence.clips.first(where: { $0.id == id }), case let .picture(.shape(shape), _, _) = clip.content,
              case let .area(area, _, _) = shape.geometry else { return nil }

        return area
    }
}

