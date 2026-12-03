//
//  ReferenceLibraryTests.swift
//  FramesTests
//
//  Created by JSilver on 11/15/26.
//

import Testing

@testable import Frames

@Suite("ReferenceLibrary Tests")
struct ReferenceLibraryTests {
    // MARK: - Property
    private let directory: PackDirectory
    private let sut: ReferenceLibrary

    // MARK: - Initializer
    init() throws {
        directory = try PackDirectory()
        try directory.addPack("house")
        let leak = directory.installed.appendingPathComponent("house/media/leak.mov").path
        sut = directory.library(mediaFacts: MediaFactTable(files: [leak: ProbedMedia.video(ProbedVideo(duration: 4, size: Size(width: 1920, height: 1080)))]))
    }

    // MARK: - Test
    @Test("a theme is <pack>/<name> in the pack's themes or an absolute path, and its place names it as written")
    func findsTheme() throws {
        // Given
        try directory.write(#"{ "defaults": { "transition": "frames/flash" } }"#, in: "house", at: "themes/house.json")
        let file = try directory.write(#"{ "baseWidth": 1080 }"#, in: "loose", at: "wide.json")

        // When
        let packTheme = try sut.theme(named: "house/house")
        let pathTheme = try sut.theme(named: file.path)
        let bareTheme = try sut.theme(named: "house")

        // Then
        #expect(packTheme == ThemeLayer(value: try Fixture.json(#"{ "defaults": { "transition": "frames/flash" } }"#), place: Place(file: "house/house", components: []), pack: "house"))
        #expect(pathTheme?.place.description == "\(file.path): top level")
        #expect(bareTheme == nil)
    }

    @Test("a template is read from the pack's templates and checked")
    func findsTemplate() throws {
        // Given
        try directory.write(
            #"""
            { "kind": "sequence", "params": { "clip": { "type": "video", "description": "the clip" }, "title": { "type": "text", "default": "New", "description": "the title" } },
              "storyline": [ { "kind": "media", "media": { "param": "clip" }, "connected": [ { "kind": "title", "text": { "param": "title" }, "style": "title" } ] } ] }
            """#,
            in: "house",
            at: "templates/leak.json"
        )

        // When
        let template = try #require(try sut.template(named: "house/leak"))

        // Then
        #expect(template.place.description == "house/leak: top level")
        #expect(template.parameters == [
            Parameter(name: "clip", type: .video, description: "the clip"),
            Parameter(name: "title", type: .text, defaultValue: .string("New"), description: "the title")
        ])
        #expect(template.references.map(\.place.description) == [
            "house/leak: storyline[0].media",
            "house/leak: storyline[0].connected[0].text"
        ])
        #expect(try sut.hasTemplate(named: "house/leak"))
    }

    @Test("a template's declared parameters are read from its params alone, so media it names that is not there does not stop them")
    func readsTemplateParameters() throws {
        // Given
        try directory.write(
            #"""
            { "kind": "sequence", "params": { "clip": { "type": "video", "default": "house/gone.mov", "description": "the clip" } },
              "storyline": [ { "kind": "media", "media": { "param": "clip" } }, { "kind": "media", "media": "house/gone.mov" } ] }
            """#,
            in: "house",
            at: "templates/promo.json"
        )

        // When
        let parameters = try sut.templateParameters(named: "house/promo")
        let missing = try sut.templateParameters(named: "house/nothing")

        // Then
        #expect(parameters == [Parameter(name: "clip", type: .video, defaultValue: .string("house/gone.mov"), description: "the clip")])
        #expect(missing == nil)
        #expect(throws: DocumentError.unknownReference(place: Place(file: "house/promo", components: [.key("storyline"), .index(1, id: nil), .key("media")]), kind: "storyline clip", reference: UnknownReference(kind: .media, name: "house/gone.mov", hint: .pack(pack: "house", names: [], nearest: nil, roles: [])))) {
            try sut.template(named: "house/promo")
        }
    }

    @Test("a template's declared parameter without a description stops where it is declared")
    func stopsOnUndescribedParameter() throws {
        // Given
        try directory.write(
            #"""
            { "kind": "sequence", "params": { "clip": { "type": "video" } }, "storyline": [ { "kind": "media", "media": { "param": "clip" } } ] }
            """#,
            in: "house",
            at: "templates/promo.json"
        )

        // When
        let error = #expect(throws: DocumentError.self) {
            try sut.templateParameters(named: "house/promo")
        }

        // Then
        #expect(error?.description == "house/promo: params.clip (parameter): missing key \"description\"")
    }

    @Test("an error in a template file names the template as it was referred to, with the place in that file")
    func namesTemplateFile() throws {
        // Given
        try directory.write(
            #"{ "kind": "sequence", "params": {}, "storyline": [ { "kind": "media", "media": "house/leak.mov", "spead": 2 } ] }"#,
            in: "house",
            at: "templates/leak.json"
        )

        // When, Then
        let error = #expect(throws: DocumentError.self) { try sut.template(named: "house/leak") }
        #expect(error?.description == #"house/leak: storyline[0] (video): unknown key "spead". Allowed: id, metadata, kind, media, colorSpace, toneMap, frameBlending, in, out, speed, crop, filter, transition, anchor, position, scale, rotation, cornerPin, opacity, blend, motionBlur, mask, trackMatte, motion, radius, border, shadow, volume, pan, fadeIn, fadeOut, audioFilter, split, keyframes, connected. Did you mean "speed"?"#)
    }

    @Test("media the probe cannot read throws the probe's failure without a place, for the place that names it to stop at")
    func givesProbeFailure() throws {
        // Given
        let leak = directory.installed.appendingPathComponent("house/media/leak.mov").path
        let sut = directory.library(
            mediaFacts: MediaFactTable(files: [:], failures: [leak: ProbeFailure("media \(leak) cannot be read")])
        )

        // When
        let error = #expect(throws: UnreadableMediaError.self) { try sut.mediaKind(of: "house/leak.mov") }

        // Then
        #expect((error?.reason as? ProbeFailure)?.description == "media \(leak) cannot be read")
    }

    @Test("a document naming media the probe cannot read stops once, at the place it names it, with the probe's reason")
    func refusesUnreadableMedia() throws {
        // Given
        let leak = directory.installed.appendingPathComponent("house/media/leak.mov").path
        let sut = directory.library(
            mediaFacts: MediaFactTable(files: [:], failures: [leak: ProbeFailure("media \(leak) cannot be read")])
        )
        try directory.write(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "house/leak.mov" } ] }"#, in: "house", at: "media/intro.json")

        // When
        let error = #expect(throws: DocumentError.self) { try sut.mediaKind(of: "house/intro.json") }

        // Then
        #expect(error?.description == #"house/intro.json: storyline[0].media (storyline clip): media "house/leak.mov" cannot be probed: media \#(leak) cannot be read"#)
    }

    @Test("media named <pack>/<file> is the file in the pack's media, and its kind is the one its probe finds")
    func findsPackMedia() throws {
        // Given
        let leak = directory.installed.appendingPathComponent("house/media/leak.mov").path

        // When
        let file = try sut.mediaFile(named: "house/leak.mov")
        let kind = try sut.mediaKind(of: "house/leak.mov")

        // Then
        #expect(file == leak)
        #expect(kind == .media(.video))
        #expect(try sut.mediaFile(named: "leak.mov") == nil)
        #expect(try sut.mediaFile(named: "nopack/leak.mov") == nil)
    }

    @Test("a PDF named <pack>/<file> is a PDF of the page count its probe finds, and media that is not there is nothing")
    func countsPackPages() throws {
        // Given
        let deck = directory.installed.appendingPathComponent("house/media/deck.pdf").path
        let sut = directory.library(mediaFacts: MediaFactTable(files: [:], pages: [deck: Array(repeating: Size(width: 612, height: 792), count: 3)]))
        try directory.write("%PDF-1.7", in: "house", at: "media/deck.pdf")

        // When
        let kind = try sut.mediaKind(of: "house/deck.pdf")

        // Then
        #expect(kind == .pdf(pageCount: 3))
        #expect(try sut.mediaKind(of: "house/leak.mov") == nil)
        #expect(try sut.mediaKind(of: "nopack/deck.pdf") == nil)
    }

    @Test("a .json document used as media is read from the pack's media, checked, and has the kind of document it is")
    func findsDocument() throws {
        // Given
        try directory.write(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "house/leak.mov" } ] }"#, in: "house", at: "media/intro.json")

        // When
        let kind = try sut.mediaKind(of: "house/intro.json")

        // Then
        #expect(kind == .media(.sequence))
    }

    @Test("a document used by file may not be a template, and its errors name it")
    func refusesTemplateByFile() throws {
        // Given
        try directory.write(
            #"{ "kind": "sequence", "params": { "c": { "type": "video", "description": "the c" } }, "storyline": [ { "kind": "media", "media": { "param": "c" } } ] }"#,
            in: "house",
            at: "media/intro.json"
        )

        // When, Then
        let error = #expect(throws: DocumentError.self) { try sut.mediaKind(of: "house/intro.json") }
        #expect(error?.description == "house/intro.json: top level (sequence): a document with params is a template and is used only as a template instance")
    }

    @Test("a document that holds itself, directly or through another, stops instead of never ending")
    func refusesSelfReference() throws {
        // Given
        let a = directory.installed.appendingPathComponent("house/media/a.json").path
        let b = directory.installed.appendingPathComponent("house/media/b.json").path
        try directory.write(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "house/b.json" } ] }"#, in: "house", at: "media/a.json")
        try directory.write(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "house/a.json" } ] }"#, in: "house", at: "media/b.json")

        // When, Then
        let error = #expect(throws: PackError.self) { try sut.mediaKind(of: "house/a.json") }
        #expect(error == .circularReference(place: Place(file: "house/a.json", components: []), files: [a, b, a]))
        #expect(error?.description == #"house/a.json: top level (document): it holds itself through "\#(a)", "\#(b)", "\#(a)", so it never ends"#)
    }

    @Test("a template that holds an instance of itself stops")
    func refusesSelfInstance() throws {
        // Given
        try directory.write(
            #"{ "kind": "sequence", "params": {}, "storyline": [ { "kind": "media", "media": { "kind": "template", "template": "house/loop" } } ] }"#,
            in: "house",
            at: "templates/loop.json"
        )

        // When, Then
        let error = #expect(throws: PackError.self) { try sut.template(named: "house/loop") }
        let file = directory.installed.appendingPathComponent("house/templates/loop.json").path
        #expect(error == .circularReference(place: Place(file: "house/loop", components: []), files: [file, file]))
    }

    @Test("a syntax error in a file names it as it was referred to")
    func namesSyntaxError() throws {
        // Given
        try directory.write(#"{ "defaults": }"#, in: "house", at: "themes/broken.json")

        // When, Then
        let error = #expect(throws: JSONError.self) { try sut.theme(named: "house/broken") }
        #expect(error?.description == "house/broken: line 1, column 15: unexpected character")
    }

    @Test(
        "media written as a path that names a directory stops, saying how a directory of frames is written as media, and a page's file the same way",
        arguments: [
            #"{ "kind": "media", "media": "@directory", "duration": 1 }"#,
            #"{ "kind": "media", "media": { "kind": "page", "file": "@directory", "page": 1 }, "duration": 1 }"#
        ]
    )
    func refusesDirectoryAsMedia(clip: String) throws {
        // Given
        let frame = try directory.write("", in: "loose", at: "frames/0000.png")
        let frames = frame.deletingLastPathComponent().path
        let document = try Fixture.json(#"{ "kind": "sequence", "storyline": [ \#(clip.replacingOccurrences(of: "@directory", with: frames)) ] }"#)

        // When, Then
        let error = #expect(throws: DocumentError.self) { try KeyChecker(mediaKinds: sut).check(document: document) }
        #expect(error?.description == #"storyline[0].media (storyline clip): media "\#(frames)" is a directory, and a directory of frames is media as {"kind": "imageSequence", "directory": "\#(frames)", "fps": <rate>}"#)
    }
}
