//
//  ThemeCommandTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 12/4/26.
//

import Foundation
import Testing

@testable import Frames
@testable import FramesCommand

@Suite("ThemeCommand Tests")
struct ThemeCommandTests {
    // MARK: - Property
    private let sut: TestShell

    // MARK: - Initializer
    init() throws {
        sut = try TestShell()
    }

    // MARK: - Test
    @Test("theme of a document prints its sequence's theme, the document's colours over the --theme font over the base theme")
    func printsDocumentTheme() throws {
        // Given
        let theme = try sut.write(##"{ "font": ["Courier"], "colors": { "accent": "#FF0000" } }"##, named: "house.json")
        let document = try sut.write(
            #"""
            { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "colors": { "accent": "#F2B705", "ink": "#101418" } },
              "storyline": [ { "kind": "solid", "color": "accent", "duration": 1 } ] }
            """#,
            named: "doc.json"
        )

        // When
        let code = sut.run(["--theme", theme, "theme", document])

        // Then
        let printed = try JSONReader().read(Data(sut.standardOutput.utf8))
        #expect(code == 0)
        #expect(sut.standardError.isEmpty)
        #expect(printed.objectValue?["font"] == .array([.string("Courier")]))
        let colors = printed.objectValue?["colors"]?.objectValue
        #expect(colors?["accent"] == .string("#F2B705"))
        #expect(colors?["ink"] == .string("#101418"))
        #expect(colors?["text"] == .string("#FFFFFF"))
        #expect(printed.objectValue?.keys == BaseTheme.value.objectValue?.keys)
    }

    @Test("theme --nested prints the theme of the sequence nested at a place, merged over the outer document's")
    func printsNestedTheme() throws {
        // Given
        let document = try sut.write(
            #"""
            { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "font": ["Courier"] },
              "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ],
              "clips": [ { "id": "inner", "at": [0, 1], "kind": "media",
                "media": { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "colors": { "ink": "#222222" } },
                  "storyline": [ { "kind": "solid", "color": "ink", "duration": 1 } ] } } ] }
            """#,
            named: "doc.json"
        )

        // When
        let outerCode = sut.run(["theme", document])
        let outer = try JSONReader().read(Data(sut.standardOutput.utf8))
        let code = sut.run(["theme", document, "--nested", "clips[0]#inner"])

        // Then
        let nested = try JSONReader().read(Data(sut.standardOutput.utf8))
        #expect(outerCode == 0)
        #expect(code == 0)
        #expect(outer.objectValue?["colors"]?.objectValue?["ink"] == nil)
        #expect(nested.objectValue?["font"] == .array([.string("Courier")]))
        #expect(nested.objectValue?["colors"]?.objectValue?["ink"] == .string("#222222"))
    }

    @Test("theme of a template prints its theme with the arguments --args gives, over the base theme")
    func printsTemplateTheme() throws {
        // Given
        let document = try sut.write(
            #"""
            { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "param": "look" },
              "params": { "look": { "type": "choice", "default": { "colors": { "ink": "#111111" } },
                                    "options": [ { "colors": { "ink": "#111111" } }, { "colors": { "ink": "#222222" } } ],
                                    "description": "the look" } },
              "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] }
            """#,
            named: "card.json"
        )
        let arguments = try sut.write(##"{ "look": { "colors": { "ink": "#222222" } } }"##, named: "args.json")

        // When
        let defaultCode = sut.run(["theme", document])
        let defaults = try JSONReader().read(Data(sut.standardOutput.utf8))
        let code = sut.run(["theme", document, "--args", arguments])

        // Then
        let argued = try JSONReader().read(Data(sut.standardOutput.utf8))
        #expect(defaultCode == 0)
        #expect(code == 0)
        #expect(defaults.objectValue?["colors"]?.objectValue?["ink"] == .string("#111111"))
        #expect(argued.objectValue?["colors"]?.objectValue?["ink"] == .string("#222222"))
        #expect(argued.objectValue?["font"] == BaseTheme.value.objectValue?["font"])
    }

    @Test("theme stops on a resolved document, which keeps no theme, and on a place that holds no nested sequence")
    func stopsOnResolvedDocumentAndUnknownPlace() throws {
        // Given
        let document = try sut.write(
            ##"{ "kind": "sequence", "format": { "size": [160, 90] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] }"##,
            named: "doc.json"
        )
        let resolved = sut.directory.file("resolved.json")
        sut.run(["resolve", document, "-o", resolved])

        // When
        let resolvedCode = sut.run(["theme", resolved])
        let resolvedError = sut.standardError
        let code = sut.run(["theme", document, "--nested", "storyline[0]"])

        // Then
        #expect(resolvedCode == 1)
        #expect(code == 1)
        #expect(resolvedError == "frames: theme: a resolved document keeps no theme, since resolve wrote what its theme gives into its clips\n")
        #expect(sut.standardError == #"frames: --nested: no compound clip or template instance is at "storyline[0]""# + "\n")
        #expect(sut.standardOutput.isEmpty)
    }

    @Test("theme --faces prints the faces of the pack fonts a pack theme's font list is set in, and of a pack template's own")
    func printsPackFaces() throws {
        // Given
        let font = try addCourier(to: try sut.addPack("house"))
        try sut.write(##"{ "font": ["Courier", "Helvetica"] }"##, to: sut.installed.appendingPathComponent("house/themes/house.json"))
        try sut.write(
            #"""
            { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "font": ["Courier"] },
              "params": { "accent": { "type": "color", "default": "#F2B705", "description": "the accent" } },
              "storyline": [ { "kind": "solid", "color": { "param": "accent" }, "duration": 1 } ] }
            """#,
            to: sut.installed.appendingPathComponent("house/templates/card.json")
        )
        let document = try sut.write(
            ##"{ "kind": "sequence", "format": { "size": [160, 90] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] }"##,
            named: "doc.json"
        )

        // When
        let code = sut.run(["--theme", "house/house", "theme", document, "--faces"])
        let printed = try JSONReader().read(Data(sut.standardOutput.utf8))
        let templateCode = sut.run(["theme", "house/card", "--faces"])

        // Then
        let template = try JSONReader().read(Data(sut.standardOutput.utf8))
        #expect(code == 0)
        #expect(templateCode == 0)
        #expect(sut.standardError.isEmpty)
        #expect(printed == .object(JSONObject(members: [JSONMember(key: "faces", value: .array(courierFaces(in: font)))])))
        #expect(template == printed)
    }

    @Test("theme --faces prints no faces for the base theme, a theme outside a pack and a document's own font list")
    func printsNoFaces() throws {
        // Given
        try addCourier(to: try sut.addPack("house"))
        try sut.write(##"{ "font": ["Courier"] }"##, to: sut.installed.appendingPathComponent("house/themes/house.json"))
        let theme = try sut.write(##"{ "font": ["Courier"] }"##, named: "house.json")
        let document = try sut.write(
            #"""
            { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "font": ["Courier"] },
              "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] }
            """#,
            named: "doc.json"
        )

        // When
        let baseCode = sut.run(["theme", "--faces"])
        let base = sut.standardOutput
        let fileCode = sut.run(["--theme", theme, "theme", document, "--faces"])
        let file = sut.standardOutput
        let code = sut.run(["--theme", "house/house", "theme", document, "--faces"])

        // Then
        #expect([baseCode, fileCode, code] == [0, 0, 0])
        #expect([base, file, sut.standardOutput].map { try? JSONReader().read(Data($0.utf8)) } == Array(
            repeating: .object(JSONObject(members: [JSONMember(key: "faces", value: .array([]))])),
            count: 3
        ))
    }

    @Test("theme --faces --nested prints the faces of the theme of the sequence nested at a place")
    func printsNestedFaces() throws {
        // Given
        let font = try addCourier(to: try sut.addPack("house"))
        try sut.write(##"{ "font": ["Courier"] }"##, to: sut.installed.appendingPathComponent("house/themes/house.json"))
        let document = try sut.write(
            #"""
            { "kind": "sequence", "format": { "size": [160, 90] }, "theme": "house/house",
              "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ],
              "clips": [
                { "id": "inner", "at": [0, 1], "kind": "media",
                  "media": { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "colors": { "ink": "#222222" } },
                    "storyline": [ { "kind": "solid", "color": "ink", "duration": 1 } ] } },
                { "id": "own", "at": [0, 1], "kind": "media",
                  "media": { "kind": "sequence", "format": { "size": [160, 90] }, "theme": { "font": ["Courier"] },
                    "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] } } ] }
            """#,
            named: "doc.json"
        )

        // When
        let code = sut.run(["theme", document, "--nested", "clips[0]#inner", "--faces"])
        let inner = try JSONReader().read(Data(sut.standardOutput.utf8))
        let ownCode = sut.run(["theme", document, "--nested", "clips[1]#own", "--faces"])

        // Then
        let own = try JSONReader().read(Data(sut.standardOutput.utf8))
        #expect(code == 0)
        #expect(ownCode == 0)
        #expect(inner == .object(JSONObject(members: [JSONMember(key: "faces", value: .array(courierFaces(in: font)))])))
        #expect(own == .object(JSONObject(members: [JSONMember(key: "faces", value: .array([]))])))
    }

    // MARK: - Private
    // Copies the machine's Courier into the pack's `fonts/`.
    @discardableResult
    private func addCourier(to pack: URL) throws -> URL {
        let font = pack.appendingPathComponent("fonts/Courier.ttc")
        try FileManager.default.createDirectory(at: font.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/System/Library/Fonts/Courier.ttc"), to: font)

        return font
    }

    // The faces of Courier in `font`, by PostScript name, as their OS/2 tables declare them: every face weight 400 and
    // width 5, and the two oblique faces italic.
    private func courierFaces(in font: URL) -> [JSONValue] {
        [
            ("Courier", 400, "normal"),
            ("Courier-Bold", 400, "normal"),
            ("Courier-BoldOblique", 400, "italic"),
            ("Courier-Oblique", 400, "italic")
        ].map { name, weight, style in
            .object(JSONObject(members: [
                JSONMember(key: "family", value: .string("Courier")),
                JSONMember(key: "name", value: .string(name)),
                JSONMember(key: "file", value: .string(font.path)),
                JSONMember(key: "weight", value: .number(Double(weight))),
                JSONMember(key: "width", value: .number(5)),
                JSONMember(key: "style", value: .string(style))
            ]))
        }
    }
}
