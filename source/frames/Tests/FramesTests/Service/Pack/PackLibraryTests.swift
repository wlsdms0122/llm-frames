//
//  PackLibraryTests.swift
//  FramesTests
//
//  Created by JSilver on 11/15/26.
//

import Foundation
import Testing

@testable import Frames

@Suite("PackLibrary Tests")
struct PackLibraryTests {
    // MARK: - Property
    private let directory: PackDirectory

    // MARK: - Initializer
    init() throws {
        directory = try PackDirectory()
    }

    // MARK: - Test
    @Test("an installed pack is found by the name of its directory, whatever its manifest calls it")
    func findsInstalledPack() throws {
        // Given
        let packDirectory = try directory.addPack("house")
        let sut = directory.packs

        // When
        let pack = try sut.pack(named: "house")

        // Then
        #expect(pack?.name == "house")
        #expect(pack?.directory.path == packDirectory.path)
        #expect(pack?.manifest.name == "A pack for tests")
    }

    @Test("a pack that ships with frames is found as if installed")
    func findsShippedPack() throws {
        // Given
        let packDirectory = try directory.addPack("frames", in: directory.shipped)
        let sut = directory.packs

        // When
        let pack = try sut.pack(named: "frames")

        // Then
        #expect(pack?.directory.path == packDirectory.path)
    }

    @Test("an installed pack of the same name as a shipped one stops")
    func refusesDuplicatePack() throws {
        // Given
        try directory.addPack("house")
        try directory.addPack("house", in: directory.shipped)
        let sut = directory.packs

        // When, Then
        let error = #expect(throws: PackError.self) { try sut.pack(named: "house") }
        let manifest = directory.installed.appendingPathComponent("house/pack.json").path
        let shipped = directory.shipped.appendingPathComponent("house").path
        #expect(error?.description == #"\#(manifest): top level (manifest): a pack named "house" ships with frames at \#(shipped), so an installed one of that name stops. Rename or remove the installed one"#)
    }

    @Test("a pack directory without a pack.json stops")
    func refusesMissingManifest() throws {
        // Given
        try FileManager.default.createDirectory(
            at: directory.installed.appendingPathComponent("loose", isDirectory: true),
            withIntermediateDirectories: true
        )
        let sut = directory.packs

        // When, Then
        let error = #expect(throws: PackError.self) { try sut.pack(named: "loose") }
        let manifest = directory.installed.appendingPathComponent("loose/pack.json").path
        #expect(error?.description == "\(manifest): top level (manifest): a pack holds a pack.json, and this one has none")
    }

    @Test("a pack written for other versions of frames stops, naming both")
    func refusesEngineOutOfRange() throws {
        // Given
        try directory.addPack("future", engine: "^2.1")
        let sut = directory.packs

        // When, Then
        let error = #expect(throws: PackError.self) { try sut.pack(named: "future") }
        let manifest = directory.installed.appendingPathComponent("future/pack.json").path
        #expect(error?.description == #"\#(manifest): engine (manifest): pack "future" is written for frames ^2.1, and this is frames \#(FramesVersion.current)"#)
    }

    @Test("a pack whose required packs are there at versions in the ranges it asks is found, an installed one and a shipped one alike")
    func findsPackWithRequirements() throws {
        // Given
        try directory.addPack("form", manifest: #"{ "engine": "^0.1", "requires": { "ocr": "^1.2", "frames": "^0.1" } }"#)
        try directory.addPack("ocr", manifest: #"{ "engine": "^0.1", "version": "1.4.0" }"#)
        try directory.addPack("frames", manifest: #"{ "engine": "^0.1", "version": "0.1.0" }"#, in: directory.shipped)
        let sut = directory.packs

        // When
        let pack = try sut.pack(named: "form")

        // Then
        #expect(pack?.manifest.requirements.map(\.pack) == ["ocr", "frames"])
    }

    @Test("two packs that require each other are both found, since a required pack's own requirements are checked when it is used")
    func findsPacksRequiringEachOther() throws {
        // Given
        try directory.addPack("one", manifest: #"{ "engine": "^0.1", "version": "1.0.0", "requires": { "other": "^1" } }"#)
        try directory.addPack("other", manifest: #"{ "engine": "^0.1", "version": "1.0.0", "requires": { "one": "^1" } }"#)
        let sut = directory.packs

        // When
        let packs = try sut.packs()

        // Then
        #expect(packs.map(\.name) == ["one", "other"])
    }

    @Test(
        "a pack that requires a pack that is not there, one at a version outside the range, one that gives no version or one whose version is not major.minor.patch stops, naming both",
        arguments: [
            (nil,
             #"pack "form" requires pack "ocr" ^1.2, and no pack of that name is installed"#),
            (#"{ "engine": "^0.1", "version": "1.1.9" }"#,
             #"pack "form" requires pack "ocr" ^1.2, and that pack is 1.1.9"#),
            (#"{ "engine": "^0.1", "version": "2.0.0" }"#,
             #"pack "form" requires pack "ocr" ^1.2, and that pack is 2.0.0"#),
            (#"{ "engine": "^0.1" }"#,
             #"pack "form" requires pack "ocr" ^1.2, and that pack gives no version"#),
            (#"{ "engine": "^0.1", "version": "1.2.0-beta.9" }"#,
             #"pack "form" requires pack "ocr" ^1.2, and that pack's version "1.2.0-beta.9" is not major.minor.patch"#),
            (#"{ "engine": "^0.1", "version": "1.4" }"#,
             #"pack "form" requires pack "ocr" ^1.2, and that pack's version "1.4" is not major.minor.patch"#)
        ] as [(String?, String)]
    )
    func refusesUnmetRequirement(required: String?, message: String) throws {
        // Given
        try directory.addPack("form", manifest: #"{ "engine": "^0.1", "requires": { "ocr": "^1.2" } }"#)
        if let required {
            try directory.addPack("ocr", manifest: required)
        }
        let sut = directory.packs

        // When, Then
        let error = #expect(throws: PackError.self) { try sut.pack(named: "form") }
        let manifest = directory.installed.appendingPathComponent("form/pack.json").path
        #expect(error?.description == "\(manifest): requires.ocr (manifest): \(message)")
    }

    @Test("a pack that is not there is none")
    func findsNoUnknownPack() throws {
        // Given
        let sut = directory.packs

        // When
        let pack = try sut.pack(named: "missing")

        // Then
        #expect(pack == nil)
    }

    @Test("a pack name that finds no pack is stopped with the pack near it, where one is, and the packs there are")
    func stopsOnUnknownPackName() throws {
        // Given
        try directory.addPack("house")
        try directory.addPack("frames", in: directory.shipped)
        try directory.write("", to: directory.installed.appendingPathComponent(".DS_Store"))
        let sut = directory.packs

        // When
        let near = try sut.unknown(packNamed: "hose")
        let far = try sut.unknown(packNamed: "grade")

        // Then
        #expect(near == UnknownPack(name: "hose", packs: ["frames", "house"]))
        #expect(near.nearest == "house")
        #expect(near.description == #"unknown pack "hose". Did you mean the pack "house"? The packs are frames, house"#)
        #expect(far.nearest == nil)
        #expect(far.description == #"unknown pack "grade". The packs are frames, house"#)
    }

    @Test("a pack name that finds no pack where there are no packs says so")
    func stopsOnPackNameWithoutPacks() throws {
        // Given
        let sut = directory.packs

        // When
        let unknown = try sut.unknown(packNamed: "grade")

        // Then
        #expect(unknown.description == #"unknown pack "grade". There are no packs"#)
    }

    @Test("installed packs live at $FRAMES_HOME/packs, and FRAMES_HOME defaults to ~/.config/frames")
    func findsFramesHome() throws {
        // Given
        let home = directory.root.appendingPathComponent("home", isDirectory: true)
        let framesHome = home.appendingPathComponent(".config/frames", isDirectory: true)
        try directory.addPack("house", in: framesHome.appendingPathComponent("packs", isDirectory: true))
        let byDefault = PackLibrary(environment: ["HOME": home.path], shipped: directory.shipped)
        let bySetting = PackLibrary(environment: ["HOME": "/nowhere", "FRAMES_HOME": framesHome.path], shipped: directory.shipped)

        // When
        let defaultPack = try byDefault.pack(named: "house")
        let settingPack = try bySetting.pack(named: "house")

        // Then
        #expect(defaultPack?.directory.standardizedFileURL.path == framesHome.appendingPathComponent("packs/house").path)
        #expect(settingPack?.directory.standardizedFileURL.path == framesHome.appendingPathComponent("packs/house").path)
    }

    @Test("every installed and shipped pack is listed in name order, and a hidden entry is no pack")
    func listsPacks() throws {
        // Given
        try directory.addPack("house")
        try directory.addPack("demo", in: directory.shipped)
        try directory.write("", to: directory.installed.appendingPathComponent(".DS_Store"))
        try directory.write("", to: directory.shipped.appendingPathComponent(".gitkeep"))
        let sut = directory.packs

        // When
        let packs = try sut.packs()

        // Then
        #expect(packs.map(\.name) == ["demo", "house"])
    }

    @Test("a pack's folder lists its names in order, without the extension its kind takes and without hidden files")
    func listsFolderNames() throws {
        // Given
        try directory.addPack("house")
        try directory.write("{}", in: "house", at: "themes/warm.json")
        try directory.write("{}", in: "house", at: "themes/cool.json")
        try directory.write("notes", in: "house", at: "themes/README.md")
        try directory.write("", in: "house", at: "themes/.gitkeep")
        try directory.write("", in: "house", at: "media/leak.mov")
        let sut = directory.packs
        let pack = try #require(try sut.pack(named: "house"))

        // When
        let themes = try sut.names(in: "themes", of: pack, pathExtension: "json")
        let media = try sut.names(in: "media", of: pack, pathExtension: nil)
        let luts = try sut.names(in: "luts", of: pack, pathExtension: "cube")

        // Then
        #expect(themes == ["cool", "warm"])
        #expect(media == ["leak.mov"])
        #expect(luts.isEmpty)
    }

    @Test(
        "a name is an absolute path or <pack>/<name>, and any other spelling, a bare name too, names nothing",
        arguments: [
            ("/abs/theme.json", PackReference.path("/abs/theme.json")),
            ("house/house", .pack(pack: "house", name: "house")),
            ("pop", nil),
            ("a/b/c", nil),
            ("house/", nil),
            ("../house", nil),
            ("house/..", nil),
            ("./x", nil),
            ("", nil)
        ]
    )
    func spellsNames(name: String, reference: PackReference?) {
        // Given, When
        let sut = PackReference(name)

        // Then
        #expect(sut == reference)
    }
}
