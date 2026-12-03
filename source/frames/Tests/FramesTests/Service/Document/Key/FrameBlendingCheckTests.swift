//
//  FrameBlendingCheckTests.swift
//  FramesTests
//
//  Created by JSilver on 11/29/26.
//

import Testing

@testable import Frames

@Suite("FrameBlendingCheck Tests")
struct FrameBlendingCheckTests {
    // MARK: - Property
    private let sut = KeyChecker(mediaKinds: Fixture.mediaKinds)

    // MARK: - Initializer
    // MARK: - Test
    @Test("a storyline clip and a media clip of a video or an image sequence take frameBlending")
    func acceptsKey() throws {
        // Given
        let document = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [
                { "kind": "media", "media": "/abs/run.mp4", "frameBlending": true,
                  "connected": [ { "at": [0, 1], "kind": "media", "media": "/abs/light-leak.mov", "frameBlending": false } ] },
                { "kind": "media", "media": { "kind": "imageSequence", "directory": "/abs/frames", "fps": 10 }, "frameBlending": true }
              ],
              "clips": [
                { "at": [0, 1], "kind": "media", "media": { "kind": "imageSequence", "directory": "/abs/frames", "fps": 10 }, "frameBlending": true }
              ] }
            """#)

        // When, Then
        try sut.check(document: document)
    }

    @Test("frameBlending is true or false")
    func refusesNonBooleanKey() throws {
        // Given
        let document = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "frameBlending": 1 } ] }
            """#)

        // When
        let error = #expect(throws: DocumentError.self) { try sut.check(document: document) }

        // Then
        #expect(error?.description == "storyline[0].frameBlending (video): expected true or false, found 1")
    }

    @Test(
        "frameBlending stops as an unknown key on a still, a page, an audio clip, a solid, a title, a compound clip and a template instance",
        arguments: [
            (
                #"{ "kind": "media", "media": "/abs/card.png", "duration": 1, "frameBlending": true }"#,
                #"storyline[0] (image): unknown key "frameBlending". Allowed: id, metadata, kind, media, colorSpace, toneMap, duration, crop, filter, transition, anchor, position, scale, rotation, cornerPin, opacity, blend, motionBlur, mask, trackMatte, radius, border, shadow, keyframes, connected"#
            ),
            (
                #"{ "kind": "media", "media": "/abs/run.mp4", "connected": [ { "kind": "media", "media": "/abs/card.png", "at": [0, 1], "frameBlending": false } ] }"#,
                #"storyline[0].connected[0] (image): unknown key "frameBlending"."#
            ),
            (
                #"{ "kind": "media", "media": "/abs/run.mp4", "connected": [ { "kind": "media", "media": { "kind": "page", "file": "/abs/deck.pdf", "page": 3 }, "at": [0, 1], "frameBlending": true } ] }"#,
                #"storyline[0].connected[0] (page): unknown key "frameBlending"."#
            ),
            (
                #"{ "kind": "media", "media": "/abs/run.mp4", "connected": [ { "kind": "audio", "media": "/abs/run.mp4", "at": 0, "frameBlending": true } ] }"#,
                #"storyline[0].connected[0] (audio): unknown key "frameBlending"."#
            ),
            (
                ##"{ "kind": "solid", "color": "#000000", "duration": 1, "frameBlending": true }"##,
                #"storyline[0] (solid): unknown key "frameBlending"."#
            ),
            (
                #"{ "kind": "media", "media": "/abs/run.mp4", "connected": [ { "kind": "title", "text": "Hi", "style": "title", "at": [0, 1], "frameBlending": true } ] }"#,
                #"storyline[0].connected[0] (title): unknown key "frameBlending"."#
            ),
            (
                #"{ "kind": "media", "media": { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4" } ] }, "frameBlending": true }"#,
                #"storyline[0] (compound): unknown key "frameBlending". Allowed: id, metadata, kind, media, in, out, speed,"#
            ),
            (
                #"{ "kind": "media", "media": "/abs/run.mp4", "connected": [ { "kind": "media", "media": { "kind": "template", "template": "pack/intro" }, "at": [0, 1], "frameBlending": false } ] }"#,
                #"storyline[0].connected[0] (compound): unknown key "frameBlending"."#
            )
        ]
    )
    func refusesKeyWhereNotTaken(
        clip: String,
        prefix: String
    ) throws {
        // Given
        let document = try Fixture.json(#"{ "kind": "sequence", "storyline": [ \#(clip) ] }"#)

        // When
        let error = #expect(throws: DocumentError.self) { try sut.check(document: document) }

        // Then
        #expect(error?.description.hasPrefix(prefix) == true, "\(error?.description ?? "")")
    }

    @Test(
        "frameBlending stops in a keyframe as a key of the clip alone, and in a theme's defaults and styles as an unknown key",
        arguments: [
            (
                #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "keyframes": [ { "at": 0, "frameBlending": true } ] } ] }"#,
                #"storyline[0].keyframes[0] (video): "frameBlending" is written on the clip alone and takes no keyframes."#
            ),
            (
                #"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4" } ], "clips": [ { "kind": "media", "media": { "kind": "imageSequence", "directory": "/abs/frames", "fps": 10 }, "at": [0, 1], "keyframes": [ { "at": 0, "frameBlending": false } ] } ] }"#,
                #"clips[0].keyframes[0] (video): "frameBlending" is written on the clip alone and takes no keyframes."#
            ),
            (
                #"{ "kind": "sequence", "theme": { "defaults": { "frameBlending": true } }, "storyline": [ { "kind": "media", "media": "/abs/run.mp4" } ] }"#,
                #"theme.defaults (defaults): unknown key "frameBlending"."#
            ),
            (
                #"{ "kind": "sequence", "theme": { "styles": { "title": { "frameBlending": true } } }, "storyline": [ { "kind": "media", "media": "/abs/run.mp4" } ] }"#,
                #"theme.styles.title (style): unknown key "frameBlending"."#
            )
        ]
    )
    func refusesKeyOffTheClip(
        document: String,
        prefix: String
    ) throws {
        // Given
        let document = try Fixture.json(document)

        // When
        let error = #expect(throws: DocumentError.self) { try sut.check(document: document) }

        // Then
        #expect(error?.description.hasPrefix(prefix) == true, "\(error?.description ?? "")")
    }

    // MARK: - Private
}
