//
//  GeometryPastMediaTests.swift
//  FramesTests
//
//  Created by JSilver on 11/19/26.
//

import Testing

@testable import Frames

@Suite("Geometry Past Media Tests")
struct GeometryPastMediaTests {
    // MARK: - Property
    private let sut = Evaluator()

    // MARK: - Initializer
    // MARK: - Test
    @Test("a crop past the media keeps the region written")
    func keepsCropPastMedia() throws {
        // When
        let sequence = try resolved(#"{ "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "crop": [-720, -540, 2880, 2160] }"#)

        // Then
        #expect(sequence.storyline.entries[0].picture.crop.values == [Crop(Rectangle(x: -720, y: -540, width: 2880, height: 2160))])
    }

    @Test("a rect parented to a storyline clip keeps its width past the media's edge")
    func drawsRectPastMedia() throws {
        // Given
        let sequence = try resolved(#"""
            { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "connected": [
              { "parent": "footage", "kind": "rect", "area": [1200, 330, 400, 60], "stroke": { "width": 8 } } ] }
            """#)

        // When
        let list = sut.displayList(of: sequence, at: 0.5)

        // Then
        let item = try #require(list.items.last)
        guard case let .path(path) = item.content, case let .rect(rectangle, _) = path.geometry else {
            Issue.record("the shape is a rect")
            return
        }
        #expect(rectangle.width == 400)
    }

    @Test("a storyline clip whose crop, conformed to the frame, lies wholly outside its media stops, as never visible")
    func refusesCropOutsideMedia() throws {
        // When, Then
        let error = #expect(throws: ResolveError.self) {
            try resolved(#"{ "kind": "media", "media": "/abs/footage.mp4", "crop": [2000, 0, 720, 540] }"#)
        }
        #expect(error?.description == "storyline[0].crop (video): never visible, since its crop conformed to its box is [2000, 0, 720, 540], which lies wholly outside its media of 1440x1080")
    }

    // MARK: - Private
    private func resolved(_ storylineClip: String) throws -> ResolvedSequence {
        let document = #"{ "kind": "sequence", "storyline": [ \#(storylineClip) ] }"#
        return try ResolvedSequence(plan: Fixture.documentPlanner.plan(Fixture.json(document)), hashes: FileHashTable())
    }
}
