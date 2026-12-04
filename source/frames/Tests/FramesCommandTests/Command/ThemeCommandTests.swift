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

    // MARK: - Private
}
