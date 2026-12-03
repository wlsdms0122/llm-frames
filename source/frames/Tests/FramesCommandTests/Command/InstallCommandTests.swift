//
//  InstallCommandTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/30/26.
//

import Foundation
import Frames
import Testing

@testable import FramesCommand

@Suite("InstallCommand Tests")
struct InstallCommandTests {
    // MARK: - Property
    private let sut: TestShell

    // A directory outside the installed packs, where a pack is made before it is installed.
    private var made: URL {
        URL(fileURLWithPath: sut.directory.file("made"), isDirectory: true)
    }

    // MARK: - Initializer
    init() throws {
        sut = try TestShell()
    }

    // MARK: - Test
    @Test("install copies the pack a directory holds to the installed packs under the directory's name, its tool still executable, and prints where it is")
    func installsPack() throws {
        // Given
        let pack = try sut.addPack("house", in: made)
        try sut.write("{}", to: pack.appendingPathComponent("themes/house.json"))
        try sut.addTool("captions", in: pack, script: "#!/bin/sh\n")
        let installed = sut.installed.appendingPathComponent("house")

        // When
        let code = sut.run(["install", pack.path + "/"])
        let output = sut.standardOutput
        let listing = sut.run(["packs", "house"])

        // Then
        #expect(code == 0)
        #expect(output == "\(installed.path)\n")
        #expect(listing == 0)
        #expect(sut.standardOutput == """
            house  House  1.2.0  Looks for the house style
            theme  house/house
            tool  house/captions  a tool for tests

            """)
        #expect(FileManager.default.isExecutableFile(atPath: installed.appendingPathComponent("tools/captions/captions.sh").path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: sut.installed.path) == ["house"])
    }

    @Test("install puts the pack in the place of an installed pack of its name, so nothing of the one before is left")
    func replacesInstalledPack() throws {
        // Given
        let before = try sut.addPack("house")
        try sut.write("{}", to: before.appendingPathComponent("themes/old.json"))
        let pack = try sut.addPack(
            "house",
            manifest: #"{ "engine": "^0.1", "name": "House", "version": "2.0.0" }"#,
            in: made
        )
        try sut.write("{}", to: pack.appendingPathComponent("themes/new.json"))

        // When
        let code = sut.run(["install", pack.path])
        sut.run(["packs", "house"])

        // Then
        #expect(code == 0)
        #expect(sut.standardOutput == """
            house  House  2.0.0  -
            theme  house/new

            """)
    }

    @Test("install replaces an installed pack that holds a directory nothing can be removed from, and no pack is listed but the new one")
    func replacesPackWithLockedDirectory() throws {
        // Given
        let before = try sut.addPack("house")
        let locked = before.appendingPathComponent("themes", isDirectory: true)
        try sut.write("{}", to: locked.appendingPathComponent("old.json"))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { unlock(sut.installed) }
        let pack = try sut.addPack(
            "house",
            manifest: #"{ "engine": "^0.1", "name": "House", "version": "2.0.0" }"#,
            in: made
        )

        // When
        let code = sut.run(["install", pack.path])
        sut.run(["packs"])

        // Then
        #expect(code == 0)
        #expect(sut.standardOutput == """
            frames  Frames  -  -
            house  House  2.0.0  -

            """)
        #expect(try FileManager.default.contentsOfDirectory(atPath: sut.installed.path) == ["house"])
    }

    @Test("install given a link to a pack's directory copies the directory under the link's name, not the link")
    func installsDirectoryOfLink() throws {
        // Given
        let pack = try sut.addPack("house-2", in: made)
        let link = made.appendingPathComponent("house")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: pack)
        let installed = sut.installed.appendingPathComponent("house")

        // When
        let code = sut.run(["install", link.path])

        // Then
        let type = try FileManager.default.attributesOfItem(atPath: installed.path)[.type] as? FileAttributeType
        #expect(code == 0)
        #expect(sut.standardOutput == "\(installed.path)\n")
        #expect(type == .typeDirectory)
    }

    @Test("install stops on a file of the pack that cannot be read, naming it, and leaves the installed pack as it was")
    func stopsOnUnreadableFile() throws {
        // Given
        let before = try sut.addPack("house")
        try sut.write("{}", to: before.appendingPathComponent("themes/old.json"))
        let pack = try sut.addPack("house", in: made)
        let file = try sut.write("{}", to: pack.appendingPathComponent("themes/new.json"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)

        // When
        let code = sut.run(["install", pack.path])
        let error = sut.standardError
        sut.run(["packs", "house"])

        // Then
        #expect(code == 1)
        #expect(error == "frames: \(file.path): the file is there but cannot be read\n")
        #expect(sut.standardOutput == """
            house  House  1.2.0  Looks for the house style
            theme  house/old

            """)
        #expect(try FileManager.default.contentsOfDirectory(atPath: sut.installed.path) == ["house"])
    }

    @Test("install stops where the installed packs cannot be written, naming where the pack would be installed, and leaves the installed pack as it was")
    func stopsOnUnwritableHome() throws {
        // Given
        let before = try sut.addPack("house")
        try sut.write("{}", to: before.appendingPathComponent("themes/old.json"))
        let pack = try sut.addPack("house", manifest: #"{ "engine": "^0.1", "version": "2.0.0" }"#, in: made)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: sut.installed.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: sut.installed.path) }

        // When
        let code = sut.run(["install", pack.path])
        let error = sut.standardError
        sut.run(["packs", "house"])

        // Then
        #expect(code == 1)
        #expect(error == "frames: \(before.path): the pack cannot be written there\n")
        #expect(sut.standardOutput == """
            house  House  1.2.0  Looks for the house style
            theme  house/old

            """)
    }

    @Test(
        "install stops on a pack that would stop when it is used, and installs nothing",
        arguments: [
            (#"{ "engine": "^2" }"#,
             #"pack.json: engine (manifest): pack "house" is written for frames ^2, and this is frames \#(FramesVersion.current)"#),
            (#"{ "engine": "^0.1", "requires": { "ocr": "^0.1" } }"#,
             #"pack.json: requires.ocr (manifest): pack "house" requires pack "ocr" ^0.1, and no pack of that name is installed"#),
            (nil,
             "pack.json: top level (manifest): a pack holds a pack.json, and this one has none")
        ] as [(String?, String)]
    )
    func stopsOnPackThatWouldStop(manifest: String?, message: String) throws {
        // Given
        let pack = made.appendingPathComponent("house", isDirectory: true)
        try FileManager.default.createDirectory(at: pack, withIntermediateDirectories: true)
        if let manifest {
            try sut.addPack("house", manifest: manifest, in: made)
        }

        // When
        let code = sut.run(["install", pack.path])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: \(pack.path)/\(message)\n")
        #expect(sut.standardOutput.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: sut.installed.path).isEmpty)
    }

    @Test("install stops on a tool that would stop when it is listed, and installs nothing")
    func stopsOnBrokenTool() throws {
        // Given
        let pack = try sut.addPack("house", in: made)
        try sut.addTool("autocut", in: pack, script: "#!/bin/sh\n")
        let manifest = try sut.write(
            #"{ "description": "cuts silence", "run": "missing.sh" }"#,
            to: pack.appendingPathComponent("tools/autocut/tool.json")
        )

        // When
        let code = sut.run(["install", pack.path])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: \(manifest.path): run (tool): \"missing.sh\" is not an executable file in the tool's directory\n")
        #expect(try FileManager.default.contentsOfDirectory(atPath: sut.installed.path).isEmpty)
    }

    @Test("install stops on a pack whose name a pack that ships with frames takes")
    func stopsOnShippedName() throws {
        // Given
        let pack = try sut.addPack("frames", in: made)

        // When
        let code = sut.run(["install", pack.path])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: \(pack.path)/pack.json: top level (manifest): a pack named \"frames\" ships with frames, so no pack of that name is installed. Rename its directory\n")
        #expect(try FileManager.default.contentsOfDirectory(atPath: sut.installed.path).isEmpty)
    }

    @Test("install takes the directory as an absolute path")
    func stopsOnRelativePath() throws {
        // When
        let code = sut.run(["install", "packs/house"])

        // Then
        #expect(code == 1)
        #expect(sut.standardError.hasPrefix("frames: install: "))
    }

    // MARK: - Private
    // Makes every directory under `directory` writable again, so the temporary directory can be removed.
    private func unlock(_ directory: URL) {
        let files = FileManager.default
        (files.enumerator(at: directory, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).forEach { url in
            try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
    }
}
