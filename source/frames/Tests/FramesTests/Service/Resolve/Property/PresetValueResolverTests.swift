//
//  PresetValueResolverTests.swift
//  FramesTests
//
//  Created by JSilver on 11/16/26.
//

import Foundation
import Testing

@testable import Frames

@Suite("PresetValueResolver Tests")
struct PresetValueResolverTests {
    // MARK: - Property
    private let directory: PackDirectory

    // MARK: - Initializer
    init() throws {
        directory = try PackDirectory()
        try directory.addPack("house")
        try directory.write(
            #"{ "description": "film", "ops": [ { "kind": "lut", "file": "house/film", "amount": 1 } ] }"#,
            in: "house",
            at: "presets/filter/film.json"
        )
        try directory.write("LUT_3D_SIZE 2", in: "house", at: "luts/film.cube")
        try directory.write(
            #"""
            { "description": "ripple", "ops": [ { "kind": "displace", "file": "house/ripple.png", "amount": 8 },
                                                { "kind": "displace", "file": "/abs/matte.png", "amount": 4, "offset": [2, -2] } ] }
            """#,
            in: "house",
            at: "presets/filter/ripple.json"
        )
        try directory.write(
            #"""
            { "description": "room", "params": { "wet": { "type": "number", "default": -6, "description": "the level" } },
              "ops": [ { "kind": "convolve", "file": "house/hall.wav", "gain": { "param": "wet" } },
                       { "kind": "convolve", "file": "/abs/ding.wav" } ] }
            """#,
            in: "house",
            at: "presets/audio/room.json"
        )
        try directory.write(
            #"{ "description": "wipe", "seconds": 1, "matte": { "media": "house/wipe.png" } }"#,
            in: "house",
            at: "presets/transition/wipe.json"
        )
        try directory.write(
            #"{ "description": "stinger", "seconds": 1, "cover": { "kind": "media", "media": "/abs/stinger.mov", "keys": [] } }"#,
            in: "house",
            at: "presets/transition/stinger.json"
        )
        try directory.write(
            #"""
            { "description": "deck", "seconds": 1, "cover": { "kind": "media", "media": { "kind": "page", "file": "house/deck.pdf", "page": 2 } },
              "matte": { "media": { "kind": "page", "file": "/abs/logo.pdf", "page": 1 } } }
            """#,
            in: "house",
            at: "presets/transition/deck.json"
        )
        try directory.write(
            #"{ "description": "zero", "seconds": 1, "matte": { "media": { "kind": "page", "file": "/abs/logo.pdf", "page": 0 } } }"#,
            in: "house",
            at: "presets/transition/zero.json"
        )
        try directory.write(
            #"{ "description": "loose", "seconds": 1, "matte": { "media": "wipe.png" } }"#,
            in: "house",
            at: "presets/transition/loose.json"
        )
    }

    // MARK: - Test
    @Test("a pack preset's LUT and matte named by <pack>/<name> are pinned in that pack's folders")
    func pinsPackFiles() throws {
        // Given
        let document = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "in": 0, "out": 2, "filter": "house/film" },
                             { "kind": "media", "media": "/abs/run.mp4", "in": 2, "out": 4, "transition": "house/wipe" } ] }
            """#)
        let pack = directory.installed.appendingPathComponent("house", isDirectory: true)

        // When
        let resolved = ResolvedDocumentWriter().document(try ResolvedSequence(plan: planner().plan(document), hashes: FileHashTable()))

        // Then
        let storyline = resolved.objectValue?["storyline"]?.arrayValue ?? []
        let entry = storyline.first?.objectValue?["filter"]?.arrayValue?.first?.objectValue
        let lut = entry?["ops"]?.arrayValue?.first?.objectValue
        let matte = storyline.last?.objectValue?["transition"]?.objectValue?["matte"]?.objectValue?["media"]?.objectValue
        #expect(lut?["file"] == .string(pack.appendingPathComponent("luts/film.cube").standardizedFileURL.path))
        #expect(matte?["file"] == .string(pack.appendingPathComponent("media/wipe.png").standardizedFileURL.path))
    }

    @Test("a pack preset's displacement maps, by <pack>/<name.ext> in the pack's media and by an absolute path, are pinned with their SHA-256")
    func pinsDisplacementMaps() throws {
        // Given
        let document = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "in": 0, "out": 2, "filter": "house/ripple" } ] }
            """#)
        let ripple = directory.installed.appendingPathComponent("house/media/ripple.png").standardizedFileURL.path

        // When
        let resolved = ResolvedDocumentWriter().document(
            try ResolvedSequence(plan: planner().plan(document), hashes: FileHashTable([ripple: "ripple-digest"]))
        )

        // Then
        let entry = resolved.objectValue?["storyline"]?.arrayValue?.first?.objectValue?["filter"]?.arrayValue?.first?.objectValue
        let operations = (entry?["ops"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(operations.map { $0["file"] } == [.string(ripple), .string("/abs/matte.png")])
        #expect(operations.map { $0["sha256"] } == [.string("ripple-digest"), .string("sha256-of-/abs/matte.png")])
    }

    @Test(
        "a displacement map that is no raster still read as its tags say stops, naming where it is chosen",
        arguments: [
            ("/abs/run.mp4", DisplacementMapRefusal.video),
            ("/abs/frames", .imageSequence),
            ("/abs/logo.pdf", .page),
            ("/abs/edit.json", .sequence),
            ("/abs/bgm.m4a", .sound),
            ("/abs/icc.png", .unconvertibleColor)
        ]
    )
    func refusesDisplacementMap(
        reference: String,
        refusal: DisplacementMapRefusal
    ) throws {
        // Given
        let icc = ProbedColorSpace(
            conversion: nil,
            primaries: nil,
            transfer: nil,
            matrix: nil,
            bitDepth: 8,
            isHighDynamicRange: false
        )
        let mediaFacts = MediaFactTable(
            files: Fixture.mediaFacts.files.merging(["/abs/icc.png": ProbedMedia.image(ProbedImage(size: Size(width: 1920, height: 1080), colorSpace: icc))]) { $1 },
            imageSequences: Fixture.mediaFacts.imageSequences,
            pages: Fixture.pages
        )
        let sut = PresetValueResolver(library: directory.library(mediaFacts: mediaFacts))
        let place = Place.root.appending(key: "filter")

        // When
        let error = #expect(throws: ResolveError.self) {
            try sut.displacementMap(reference, place: place, kind: .clip(.media(.video)))
        }

        // Then
        #expect(error == .unusableDisplacementMap(place: place, kind: .clip(.media(.video)), reference: reference, refusal: refusal))
    }

    @Test("a displacement map that is not there, or named by a bare name, stops")
    func refusesMissingDisplacementMap() throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())

        // When
        let missing = #expect(throws: ResolveError.self) {
            try sut.displacementMap("/abs/none.png", place: .root, kind: .clip(.media(.video)))
        }
        let bare = #expect(throws: ResolveError.self) {
            try sut.displacementMap("ripple.png", place: .root, kind: .clip(.media(.video)))
        }

        // Then
        #expect(missing == .unknownReference(place: .root, kind: .clip(.media(.video)), reference: UnknownReference(kind: .media, name: "/abs/none.png", hint: nil)))
        #expect(bare == .unknownReference(place: .root, kind: .clip(.media(.video)), reference: UnknownReference(kind: .media, name: "ripple.png", hint: .spelling(nearest: nil))))
    }

    @Test("a pack preset's impulse responses, by <pack>/<name.ext> in the pack's media and by an absolute path, are pinned with their SHA-256")
    func pinsImpulseResponses() throws {
        // Given
        let document = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "in": 0, "out": 2 } ],
              "clips": [ { "kind": "audio", "media": "/abs/bgm.m4a", "audioFilter": "house/room" } ] }
            """#)
        let hall = directory.installed.appendingPathComponent("house/media/hall.wav").standardizedFileURL.path

        // When
        let resolved = ResolvedDocumentWriter().document(
            try ResolvedSequence(plan: planner().plan(document), hashes: FileHashTable([hall: "hall-digest"]))
        )

        // Then
        let sound = resolved.objectValue?["audio"]?.arrayValue?.last?.objectValue
        let entry = sound?["audioFilter"]?.arrayValue?.first?.objectValue
        let operations = (entry?["ops"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(operations.map { $0["kind"] } == [.string("convolve"), .string("convolve")])
        #expect(operations.map { $0["file"] } == [.string(hall), .string("/abs/ding.wav")])
        #expect(operations.map { $0["sha256"] } == [.string("hall-digest"), .string("sha256-of-/abs/ding.wav")])
        #expect(operations.allSatisfy { $0["gain"] != nil })
    }

    @Test(
        "an impulse response that is no sound an impulse response can be stops, naming where it is chosen",
        arguments: [
            ("/abs/card.png", ImpulseResponseRefusal.noSound),
            ("/abs/short.mp4", .noSound),
            ("/abs/frames", .imageSequence),
            ("/abs/logo.pdf", .page),
            ("/abs/edit.json", .sequence),
            ("/abs/silence.wav", .noSamples),
            ("/abs/long.wav", .tooLong(duration: 31, longest: 30))
        ]
    )
    func refusesImpulseResponse(
        reference: String,
        refusal: ImpulseResponseRefusal
    ) throws {
        // Given
        let sut = PresetValueResolver(library: directory.library(mediaFacts: impulseResponseFacts()))
        let place = Place.root.appending(key: "audioFilter")

        // When
        let error = #expect(throws: ResolveError.self) {
            try sut.impulseResponse(reference, place: place, kind: .clip(.media(.audio)))
        }

        // Then
        #expect(error == .unusableImpulseResponse(place: place, kind: .clip(.media(.audio)), reference: reference, refusal: refusal))
    }

    @Test("an impulse response of exactly 30 seconds is taken as its path")
    func takesLongestImpulseResponse() throws {
        // Given
        let sut = PresetValueResolver(library: directory.library(mediaFacts: impulseResponseFacts()))

        // When
        let path = try sut.impulseResponse("/abs/hall.wav", place: .root, kind: .clip(.media(.audio)))

        // Then
        #expect(path == "/abs/hall.wav")
    }

    @Test("an impulse response that is not there, or in a pack that is not installed, stops")
    func refusesMissingImpulseResponse() throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())

        // When
        let missing = #expect(throws: ResolveError.self) {
            try sut.impulseResponse("/abs/none.wav", place: .root, kind: .clip(.media(.audio)))
        }
        let unknownPack = #expect(throws: ResolveError.self) {
            try sut.impulseResponse("nopack/hall.wav", place: .root, kind: .clip(.media(.audio)))
        }

        // Then
        #expect(missing == .unknownReference(place: .root, kind: .clip(.media(.audio)), reference: UnknownReference(kind: .media, name: "/abs/none.wav", hint: nil)))
        #expect(unknownPack == .unknownReference(place: .root, kind: .clip(.media(.audio)), reference: UnknownReference(kind: .media, name: "nopack/hall.wav", hint: .unknownPack(pack: "nopack", packs: ["house"], nearest: nil))))
    }

    @Test("a cover named by an absolute path in a pack preset keeps that path")
    func keepsAbsolutePath() throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())
        let preset = try #require(try presets().transition(PresetInstance(name: "house/stinger")))

        // When
        let resolved = try sut.transition(preset, theme: .base, place: .root, kind: .clip(.media(.video)))

        // Then
        #expect(resolved.cover?.source == .media("/abs/stinger.mov"))
    }

    @Test("a cover and a matte take a page of a PDF as {file, page}, its file found as any preset file is")
    func readsPageMedia() throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())
        let preset = try #require(try presets().transition(PresetInstance(name: "house/deck")))
        let deck = directory.installed.appendingPathComponent("house/media/deck.pdf").standardizedFileURL.path

        // When
        let resolved = try sut.transition(preset, theme: .base, place: .root, kind: .clip(.media(.video)))

        // Then
        #expect(resolved.cover?.source == .page(deck, page: 2))
        #expect(resolved.matte?.media == "/abs/logo.pdf")
        #expect(resolved.matte?.page == 1)
    }

    @Test("a cover's or a matte's page that is not a whole number from 1 stops at the key check")
    func refusesPageBelowOne() {
        // When
        let error = #expect(throws: (any Error).self) { try presets().transition(PresetInstance(name: "house/zero")) }

        // Then
        #expect("\(error.map { "\($0)" } ?? "")".contains("matte.media.page"))
    }

    @Test("a matte named by a bare name names no file and stops")
    func stopsOnBareName() throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())
        let preset = try #require(try presets().transition(PresetInstance(name: "house/loose")))

        // When
        let error = #expect(throws: ResolveError.self) {
            try sut.transition(preset, theme: .base, place: .root, kind: .clip(.media(.video)))
        }

        // Then
        #expect(error == .unknownReference(place: .root, kind: .clip(.media(.video)), reference: UnknownReference(kind: .media, name: "wipe.png", hint: .spelling(nearest: nil))))
    }

    @Test("a cover colour named in a preset is written as the theme's value, color(srgb r g b / a)")
    func resolvesCoverColor() throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())
        let preset = TransitionPreset(
            description: "",
            seconds: 1,
            over: .incoming,
            audio: .constantPower,
            incoming: nil,
            outgoing: nil,
            cover: Cover(source: .solid("shadow"), span: Span(ease: .linear, keys: [])),
            matte: nil
        )

        // When
        let resolved = try sut.transition(preset, theme: .base, place: .root, kind: .clip(.media(.video)))

        // Then
        #expect(resolved.cover?.source == .solid("color(srgb 0 0 0 / 0.5019607843137255)"))
    }

    @Test(
        "a bloom colour is written as color(srgb r g b / a), a theme colour by its value",
        arguments: [
            ("shadow", "color(srgb 0 0 0 / 0.5019607843137255)"),
            ("#ffffff", "color(srgb 1 1 1 / 1)"),
            ("color(srgb 0.5 0.25 2 / 0.5)", "color(srgb 0.5 0.25 2 / 0.5)")
        ]
    )
    func resolvesBloomColor(
        written: String,
        resolved: String
    ) throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())

        // When
        let operation = try sut.operation(
            .bloom(amount: 0.5, radius: 4, color: written),
            theme: .base,
            place: .root,
            kind: .clip(.media(.video))
        )

        // Then
        #expect(operation == .bloom(amount: 0.5, radius: 4, color: resolved))
    }

    @Test(
        "a colour a preset names that the theme does not hold stops, listing the theme's colours and naming one near it",
        arguments: [
            (
                "glow",
                #"top level (video): the preset names the colour "glow", which is not in the theme's colors, which hold "accent", "background", "shadow", "text""#
            ),
            (
                "acent",
                #"top level (video): the preset names the colour "acent", which is not in the theme's colors, which hold "accent", "background", "shadow", "text". Did you mean "accent"?"#
            )
        ]
    )
    func stopsOnUnknownColor(
        color: String,
        message: String
    ) throws {
        // Given
        let sut = PresetValueResolver(library: directory.library())

        // When
        let error = #expect(throws: ResolveError.self) {
            try sut.operation(.bloom(amount: 0.5, radius: 4, color: color), theme: .base, place: .root, kind: .clip(.media(.video)))
        }

        // Then
        #expect(error == .unknownPresetColor(
            place: .root,
            kind: .clip(.media(.video)),
            name: color,
            colors: ["accent", "background", "shadow", "text"]
        ))
        #expect(error?.description == message)
    }

    // MARK: - Private
    private func presets() -> PresetLibrary {
        PresetLibrary(packs: directory.packs)
    }

    // `/abs/silence.wav` is sound of no length, `/abs/long.wav` of 31 seconds and `/abs/hall.wav` of 30.
    private func impulseResponseFacts() -> MediaFactTable {
        let sound = { (duration: Double) in
            ProbedMedia.sound(ProbedSound(channels: 2, sampleRate: 48000), duration: duration)
        }

        return MediaFactTable(
            files: Fixture.mediaFacts.files.merging([
                "/abs/silence.wav": sound(0),
                "/abs/long.wav": sound(31),
                "/abs/hall.wav": sound(30)
            ]) { $1 },
            imageSequences: Fixture.mediaFacts.imageSequences,
            pages: Fixture.pages
        )
    }

    // The pack's matte, displacement map and impulse response are probed as any other media.
    private func planner() -> DocumentPlanner {
        let wipe = directory.installed.appendingPathComponent("house/media/wipe.png").standardizedFileURL.path
        let ripple = directory.installed.appendingPathComponent("house/media/ripple.png").standardizedFileURL.path
        let hall = directory.installed.appendingPathComponent("house/media/hall.wav").standardizedFileURL.path
        let still = ProbedMedia.image(ProbedImage(size: Size(width: 1080, height: 1920)))
        let room = ProbedMedia.sound(ProbedSound(channels: 2, sampleRate: 48000), duration: 2)
        let mediaFacts = MediaFactTable(
            files: Fixture.mediaFacts.files.merging([wipe: still, ripple: still, hall: room]) { $1 },
            imageSequences: Fixture.mediaFacts.imageSequences
        )
        let library = directory.library(mediaFacts: mediaFacts)

        return DocumentPlanner(
            mediaFacts: mediaFacts,
            presets: presets(),
            shaper: Fixture.shaper,
            library: library
        )
    }
}
