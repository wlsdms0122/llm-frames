//
//  ClipBoxPlacementTests.swift
//  FramesTests
//
//  Created by JSilver on 12/1/26.
//

import Testing

@testable import Frames

// Each clip is a sequence clip over `/abs/footage.mp4`.
@Suite("ClipBoxPlacement Tests")
struct ClipBoxPlacementTests {
    // MARK: - Property
    private let sut = Fixture.sequencePlanner

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a clip with a box is placed by that box or by its corner pin, and a clip placed by its area or its points, an adjustment or an audio clip has no box",
        arguments: [
            (#"{ "kind": "rect", "fill": "accent", "at": [0, 3], "area": [10, 10, 100, 100] }"#, "none"),
            (#"{ "kind": "ellipse", "fill": "accent", "at": [0, 3], "area": [10, 10, 100, 100] }"#, "none"),
            (#"{ "kind": "null", "at": [0, 3], "area": [10, 10, 100, 100] }"#, "none"),
            (#"{ "kind": "path", "fill": "accent", "at": [0, 3], "points": [[0, 0], [100, 0], [100, 100]] }"#, "none"),
            (#"{ "kind": "title", "text": "Hello", "style": "subtitle", "at": [0, 3] }"#, "box"),
            (#"{ "kind": "media", "media": "/abs/card.png", "at": [0, 3], "width": 300 }"#, "box"),
            (#"{ "kind": "rect", "fill": "accent", "at": [0, 3], "width": 40, "height": 20 }"#, "box"),
            (#"{ "kind": "null", "at": [0, 3], "width": 40, "height": 20 }"#, "box"),
            (#"{ "kind": "title", "text": "Hello", "style": "subtitle", "at": [0, 3], "cornerPin": [[100, 100], [500, 120], [480, 400], [120, 380]] }"#, "cornerPin"),
            (#"{ "kind": "media", "media": "/abs/card.png", "at": [0, 3], "cornerPin": [[100, 100], [500, 120], [480, 400], [120, 380]] }"#, "cornerPin"),
            (#"{ "kind": "rect", "fill": "accent", "at": [0, 3], "width": 40, "height": 20, "cornerPin": [[100, 100], [500, 120], [480, 400], [120, 380]] }"#, "cornerPin"),
            (#"{ "kind": "audio", "media": "/abs/ding.wav", "at": 0 }"#, "none"),
            (#"{ "kind": "adjustment", "adjust": "frames/warm", "at": [0, 3] }"#, "none")
        ]
    )
    func placesBoxByKind(clip: String, expected: String) throws {
        // When
        let geometry = try geometry(of: clip)

        // Then
        #expect(name(of: geometry.placement) == expected)
    }

    @Test(
        "a shape or a null placed by its area or its points holds it in its geometry plan with the position written for its anchor point, and none where none is written",
        arguments: [
            (#"{ "kind": "rect", "fill": "accent", "at": [0, 3], "area": [10, 10, 100, 100], "position": [50, 60] }"#, true),
            (#"{ "kind": "rect", "fill": "accent", "at": [0, 3], "area": [10, 10, 100, 100] }"#, false),
            (#"{ "kind": "null", "at": [0, 3], "area": [10, 10, 100, 100], "position": [50, 60] }"#, true),
            (#"{ "kind": "null", "at": [0, 3], "area": [10, 10, 100, 100] }"#, false),
            (#"{ "kind": "path", "fill": "accent", "at": [0, 3], "points": [[0, 0], [100, 0], [100, 100]], "position": [50, 60] }"#, true),
            (#"{ "kind": "path", "fill": "accent", "at": [0, 3], "points": [[0, 0], [100, 0], [100, 100]] }"#, false)
        ]
    )
    func keepsWrittenPosition(clip: String, isWritten: Bool) throws {
        // When
        let appearance = try geometry(of: clip).appearance

        // Then
        switch (appearance.drawing, appearance.shape?.geometry) {
        case let (.null(.area(_, position, _)), _),
            let (_, .area(_, _, position, _)?),
            let (_, .points(_, _, position, _)?):
            #expect(position == (isWritten ? .value(.point(Point(x: 50, y: 60))) : nil))

        default:
            Issue.record("expected a shape or a null placed by its area or its points")
        }
    }

    // MARK: - Private
    private func geometry(of clip: String) throws -> ClipGeometry {
        let document = #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4" } ], "clips": [ \#(clip) ] }"#
        return try sut.plan(Fixture.planner.plan(document: Fixture.json(document))).clips[0]
    }

    private func name(of placement: ClipBoxPlacement?) -> String {
        switch placement {
        case .box:
            "box"

        case .cornerPin:
            "cornerPin"

        case nil:
            "none"
        }
    }
}
