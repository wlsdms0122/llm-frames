//
//  ResolvedFrameBlendingTests.swift
//  FramesTests
//
//  Created by JSilver on 11/29/26.
//

import Testing

@testable import Frames

@Suite("ResolvedFrameBlending Tests")
struct ResolvedFrameBlendingTests {
    // MARK: - Property
    private let sut = ResolvedDocumentReader()
    private let writer = ResolvedDocumentWriter()

    // A storyline of a video with frames, an image sequence, a still, a solid and a compound clip whose video blends
    // its frames, and clips of a video, an image sequence, a still, a compound clip, a title and a sound.
    private static let document = ##"""
        { "kind": "sequence", "format": { "size": [1920, 1080] },
          "storyline": [
            { "kind": "media", "media": "/abs/leak.mov", "in": 0, "out": 1,
              "connected": [ { "at": [0, 1], "kind": "media", "media": "/abs/short.mp4", "frameBlending": true } ] },
            { "kind": "media", "media": { "kind": "imageSequence", "directory": "/abs/frames", "fps": 10 }, "in": 0, "out": 1, "frameBlending": true },
            { "kind": "media", "media": "/abs/page.png", "duration": 1 },
            { "kind": "solid", "color": "#000000", "duration": 1 },
            { "kind": "media", "media": { "kind": "sequence", "format": { "size": [1920, 1080] },
                                          "storyline": [ { "kind": "media", "media": "/abs/leak.mov", "in": 0, "out": 1, "frameBlending": true } ] } } ],
          "clips": [
            { "at": [0, 1], "kind": "media", "media": { "kind": "imageSequence", "directory": "/abs/frames", "fps": 10 } },
            { "at": [0, 1], "kind": "media", "media": "/abs/page.png", "width": 20 },
            { "at": [0, 1], "kind": "media", "media": { "kind": "sequence", "format": { "size": [1920, 1080] },
                                                         "storyline": [ { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 1 } ] } },
            { "at": [0, 1], "kind": "title", "text": "Hi", "style": "title" },
            { "kind": "audio", "media": "/abs/bgm.m4a", "at": 0 } ] }
        """##

    // MARK: - Initializer
    // MARK: - Test
    @Test("a clip of a video or an image sequence resolves its frameBlending, false by default, and one of other media none")
    func resolvesKey() throws {
        // When
        let sequence = try resolved(Self.document)

        // Then
        #expect(sequence.storyline.entries.map { storylineMedia($0)?.isFrameBlended } == [false, true, nil, nil, nil])
        #expect(clipsByPlace(sequence) == [
            "storyline[0].connected[0]": true,
            "clips[0]": false,
            "clips[1]": nil,
            "clips[2]": nil
        ])
        guard case let .nested(nested)? = storylineMedia(sequence.storyline.entries.last)?.media else {
            Issue.record("the compound clip is not nested")
            return
        }
        #expect(storylineMedia(nested.storyline.entries.first)?.isFrameBlended == true)
    }

    @Test("every entry of a media clip writes frameBlending after toneMap, false written out, and null where it takes none")
    func writesKey() throws {
        // When
        let root = try writtenRoot()

        // Then
        let storyline = (root["storyline"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(storyline.map { $0["frameBlending"] } == [.bool(false), .bool(true), .null, .null, .null])
        let clips = (root["clips"]?.arrayValue ?? []).compactMap(\.objectValue)
        let written = Dictionary(uniqueKeysWithValues: clips.compactMap { clip -> (String, JSONValue?)? in
            guard let place = clip["place"]?.stringValue else { return nil }
            return (place, clip["frameBlending"])
        })
        #expect(written == [
            "storyline[0].connected[0]": .bool(true),
            "clips[0]": .bool(false),
            "clips[1]": .null,
            "clips[2]": .null,
            "clips[3]": nil
        ])
        let audio = (root["audio"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(audio.allSatisfy { !$0.contains("frameBlending") })
        for entry in storyline.filter({ $0["kind"] == .string("media") }) + clips.filter({ $0.contains("toneMap") }) {
            let keys = entry.keys
            let toneMap = try #require(keys.firstIndex(of: "toneMap"))
            #expect(keys[toneMap + 1] == "frameBlending")
        }
    }

    @Test("a resolved document with frameBlending true, false and null reads back to the model it was written from")
    func roundTrips() throws {
        // Given
        let sequence = try resolved(Self.document)

        // When
        let read = try sut.read(writer.write(sequence))

        // Then
        #expect(read == sequence)
    }

    @Test("a video whose probe gives no frame timestamps is pinned without frames and writes frameBlending null")
    func writesNullForVideoWithoutFrames() throws {
        // Given
        let document = #"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "frameBlending": true } ] }
            """#

        // When
        let sequence = try resolved(document)
        let root = try #require(try JSONReader().read(writer.write(sequence)).objectValue)

        // Then
        #expect(storylineMedia(sequence.storyline.entries.first)?.isFrameBlended == nil)
        #expect(root["storyline"]?.arrayValue?.first?.objectValue?["frameBlending"] == .null)
        #expect(try sut.read(writer.write(sequence)) == sequence)
    }

    @Test(
        "an entry that writes true or false where it takes none stops reading, naming its place",
        arguments: [
            ("storyline", 2, "true", "storyline[2].frameBlending (storyline clip): only a video or an image sequence blends its frames, so it is null here, found true"),
            ("storyline", 3, "false", "storyline[3].frameBlending (storyline clip): an entry of kind solid has no frameBlending, so it is null, found false"),
            ("storyline", 4, "true", "storyline[4].frameBlending (storyline clip): only a video or an image sequence blends its frames, so it is null here, found true"),
            ("clips", 2, "false", "clips[2].frameBlending (clip): only a video or an image sequence blends its frames, so it is null here, found false"),
            ("clips", 3, "true", "clips[3].frameBlending (clip): only a video or an image sequence blends its frames, so it is null here, found true")
        ]
    )
    func refusesKeyWhereNotTaken(
        list: String,
        index: Int,
        value: String,
        message: String
    ) throws {
        // Given
        let document = try setting(value, at: index, of: list)

        // When
        let error = #expect(throws: DocumentError.self) { try sut.read(document) }

        // Then
        #expect(error?.description == message)
    }

    @Test(
        "an entry of a video or an image sequence whose frameBlending is null stops",
        arguments: [
            ("storyline", 1, "null", "storyline[1].frameBlending (storyline clip): expected true or false, found null"),
            ("clips", 1, "null", "clips[1].frameBlending (clip): expected true or false, found null")
        ]
    )
    func refusesNullWhereTaken(
        list: String,
        index: Int,
        value: String,
        message: String
    ) throws {
        // Given
        let document = try setting(value, at: index, of: list)

        // When
        let error = #expect(throws: DocumentError.self) { try sut.read(document) }

        // Then
        #expect(error?.description == message)
    }

    @Test("a resolved storyline entry or clips entry of media without frameBlending stops")
    func refusesMissingKey() throws {
        // Given
        let root = try writtenRoot()
        let storyline = (root["storyline"]?.arrayValue ?? []).compactMap(\.objectValue)
        let clips = (root["clips"]?.arrayValue ?? []).compactMap(\.objectValue)
        let index = try #require(clips.firstIndex { $0["place"] == .string("clips[0]") })
        var withoutClipKey = clips.map(JSONValue.object)
        withoutClipKey[index] = .object(removing("frameBlending", from: clips[index]))
        let withoutEntryKey = root.setting(
            "storyline",
            to: .array([.object(removing("frameBlending", from: storyline[0]))] + storyline.dropFirst().map(JSONValue.object))
        )

        // When
        let entryError = #expect(throws: DocumentError.self) { try sut.read(JSONWriter().write(.object(withoutEntryKey))) }
        let clipError = #expect(throws: DocumentError.self) {
            try sut.read(JSONWriter().write(.object(root.setting("clips", to: .array(withoutClipKey)))))
        }

        // Then
        #expect(entryError?.description == #"storyline[0] (storyline clip): missing key "frameBlending""#)
        #expect(clipError?.description == #"clips[\#(index)] (clip): missing key "frameBlending""#)
    }

    @Test(
        "a resolved image sequence whose frames do not hold one time for each of its files, or that has no file, stops",
        arguments: [false, true]
    )
    func refusesImageSequenceWithoutFrameForEachFile(isEmpty: Bool) throws {
        // Given
        let root = try writtenRoot()
        var storyline = try #require(root["storyline"]?.arrayValue)
        let entry = try #require(storyline[1].objectValue)
        let media = try #require(entry["media"]?.objectValue)
        let frames = try #require(media["frames"]?.arrayValue)
        let edited = isEmpty
            ? media.setting("files", to: .array([])).setting("frames", to: .array([]))
            : media.setting("frames", to: .array(frames + [.number(9)]))
        storyline[1] = .object(entry.setting("media", to: .object(edited)))

        // When
        let error = #expect(throws: DocumentError.self) {
            try sut.read(JSONWriter().write(.object(root.setting("storyline", to: .array(storyline)))))
        }

        // Then
        #expect(
            error?.description
                == "storyline[1].media.frames (storyline clip): an image sequence's frames hold one time for each of its files, and at least one"
        )
    }

    // MARK: - Private
    private func resolved(_ document: String) throws -> ResolvedSequence {
        try ResolvedSequence(plan: Fixture.documentPlanner.plan(Fixture.json(document)), hashes: FileHashTable())
    }

    private func writtenRoot() throws -> JSONObject {
        try #require(try JSONReader().read(writer.write(resolved(Self.document))).objectValue)
    }

    // The written document with `frameBlending` set to `value` on entry `index` of `list`. A reading stop names an
    // entry by its index in the resolved document, and the written clips of `document` are the clip at
    // storyline[0].connected[0], then clips[0] to clips[3].
    private func setting(
        _ value: String,
        at index: Int,
        of list: String
    ) throws -> String {
        let root = try writtenRoot()
        var entries = try #require(root[list]?.arrayValue)
        let entry = try #require(entries[index].objectValue)
        entries[index] = .object(entry.setting("frameBlending", to: try JSONReader().read(value)))

        return JSONWriter().write(.object(root.setting(list, to: .array(entries))))
    }

    private func removing(
        _ key: String,
        from object: JSONObject
    ) -> JSONObject {
        JSONObject(members: object.members.filter { $0.key != key })
    }

    private func storylineMedia(_ entry: ResolvedStorylineClip?) -> ResolvedStorylineMedia? {
        guard case let .media(media) = entry?.content else { return nil }

        return media
    }

    // Each picture clip's place with its media's frame blending, nil for media that takes none.
    private func clipsByPlace(_ sequence: ResolvedSequence) -> [String: Bool?] {
        Dictionary(uniqueKeysWithValues: sequence.clips.compactMap { clip -> (String, Bool?)? in
            guard case let .picture(.media(media), _, _) = clip.content else { return nil }
            return (clip.place, media.isFrameBlended)
        })
    }
}
