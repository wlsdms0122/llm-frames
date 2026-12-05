//
//  CommandShellTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/17/26.
//

import Foundation
import Frames
import Testing

@testable import FramesCommand

@Suite("CommandShell Tests")
struct CommandShellTests {
    // MARK: - Property
    // A tool that writes its path and its arguments, one a line, to the file `FRAMES_TEST_RECORD` names.
    private static let recordingScript = """
        #!/bin/sh
        printf '%s\\n' "$0" "$@" > "$FRAMES_TEST_RECORD"

        """

    private let sut: TestShell

    // The file a tool of these tests writes what it was given to.
    private var record: String {
        sut.directory.file("record.txt")
    }

    // MARK: - Initializer
    init() throws {
        sut = try TestShell()
    }

    // MARK: - Test
    @Test("--version prints the version and the commit of the build and exits with 0")
    func printsVersion() {
        // Given, When
        let code = sut.run(["--version"])

        // Then
        let commit = FramesCommit.current.map { " (\($0))" } ?? ""
        #expect(code == 0)
        #expect(sut.standardOutput == "\(FramesVersion.current)\(commit)\n")
        #expect(sut.standardError.isEmpty)
    }

    @Test("without arguments frames prints usage on standard error and exits with 64, and so it does with no command")
    func printsUsage() {
        // Given, When
        let optionsOnly = sut.run(["--theme", "house/house"])
        let code = sut.run([])

        // Then
        #expect(code == 64)
        #expect(optionsOnly == 64)
        #expect(sut.standardOutput.isEmpty)
        #expect(sut.standardError == CommandUsage().text)
    }

    @Test("--help prints the usage and the global options on standard output and exits with 0, after global options too")
    func printsHelp() {
        // Given, When
        let code = sut.run(["--help"])
        let output = sut.standardOutput
        let optioned = sut.run(["--theme", "house/house", "--shaper", "coretext", "--help"])

        // Then
        #expect(code == 0)
        #expect(optioned == 0)
        #expect(output == CommandUsage().help)
        #expect(output.hasPrefix(CommandUsage().text))
        #expect(output.contains(" The renderer. Known: metal, quartz. Default: metal.\n"))
        #expect(sut.standardOutput == output)
        #expect(sut.standardError.isEmpty)
    }

    @Test(
        "<command> --help prints that command's help on standard output, led by its line of the usage, and exits with 0",
        arguments: CommandTable.commands.map(\.name)
    )
    func printsCommandHelp(name: String) throws {
        // Given
        let command = try #require(CommandTable.commands.first { $0.name == name })
        let usageLine = try #require(
            CommandUsage().text.split(separator: "\n").first { $0 == name || $0.hasPrefix(name + " ") }
        )
        let synopsis = usageLine.dropFirst(name.count).drop { $0 == " " }

        // When
        let code = sut.run([name, "--help"])

        // Then
        let firstLine = sut.standardOutput.split(separator: "\n", omittingEmptySubsequences: false).first
        #expect(code == 0)
        #expect(sut.standardOutput == CommandHelp(command).text)
        #expect(firstLine.map(String.init) == (synopsis.isEmpty ? "frames \(name)" : "frames \(name) \(synopsis)"))
        #expect(sut.standardError.isEmpty)
    }

    @Test(
        "--help anywhere among a command's arguments prints its help and checks none of them",
        arguments: [
            (["render", "/nowhere/doc.json", "--fps", "30", "--help"], "render"),
            (["render", "--help", "relative.json", "-o"], "render"),
            (["still", "/nowhere/doc.json", "--at", "--help"], "still"),
            (["--theme", "house/house", "timeline", "nopack/intro", "--help", "--json"], "timeline")
        ]
    )
    func printsHelpAfterArguments(
        arguments: [String],
        name: String
    ) throws {
        // Given
        let command = try #require(CommandTable.commands.first { $0.name == name })

        // When
        let code = sut.run(arguments)

        // Then
        #expect(code == 0)
        #expect(sut.standardOutput == CommandHelp(command).text)
        #expect(sut.standardError.isEmpty)
    }

    @Test(
        "the global options before --help are checked as for any command, and --help takes nothing after it",
        arguments: [
            (["--renderer", "skia", "--help"], #"--renderer: unknown renderer "skia". Known: metal, quartz"#),
            (["--shaper", "harfbuzz", "render", "--help"], #"--shaper: unknown shaping provider "harfbuzz". Known: coretext"#),
            (["--theme", "a/b", "--theme", "c/d", "--help"], "--theme is given more than once"),
            (["--help", "render"], #"--help takes no arguments, found "render". A command's help is frames <command> --help"#),
            (["--version", "--help"], #"--version takes no arguments, found "--help""#)
        ]
    )
    func stopsBeforeHelp(
        arguments: [String],
        message: String
    ) {
        // Given, When
        let code = sut.run(arguments)

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: \(message)\n")
        #expect(sut.standardOutput.isEmpty)
    }

    @Test(
        "what stops prints frames: and the reason on standard error and exits with 1",
        arguments: [
            (["resolve", "/abs/doc.json"], "resolve: missing -o <resolved.json>"),
            (["timeline", "--json"], "timeline: missing <document.json>"),
            (["timeline", "/abs/doc.json", "--fps", "30"], #"timeline: unknown option "--fps". Allowed: --at, --nested, --args, --json"#),
            (["timeline", "/abs/doc.json", "--args"], "timeline: --args takes a value, <args.json>"),
            (["timeline", "/abs/doc.json", "--nested"], "timeline: --nested takes a value, <place>"),
            (
                ["timeline", "doc.json"],
                #"timeline: the document "doc.json" is not an absolute path, <pack>/<name> or -, and paths are absolute"#
            ),
            (["timeline", "a/b/c.json"], #"timeline: the document "a/b/c.json" is not an absolute path, <pack>/<name> or -, and paths are absolute"#),
            (["timeline", "/nowhere/doc.json"], "/nowhere/doc.json: the file is not there"),
            (["timeline", "nopack/intro"], #"timeline: unknown template "nopack/intro". There is no pack "nopack", and the packs are frames"#),
            (["--decoder", "ffmpeg", "theme"], #"--decoder: unknown decoder "ffmpeg". Known: avfoundation, avfoundation-cpu"#),
            (["--decoder", "avfoundaton", "theme"], #"--decoder: unknown decoder "avfoundaton". Known: avfoundation, avfoundation-cpu. Did you mean "avfoundation"?"#),
            (["--renderer", "skia", "theme"], #"--renderer: unknown renderer "skia". Known: metal, quartz"#),
            (["--shaper", "harfbuzz", "theme"], #"--shaper: unknown shaping provider "harfbuzz". Known: coretext"#),
            (["--mixer", "core", "theme"], #"--mixer: unknown mixer "core". Known: avfoundation"#),
            (["--encoder", "ffmpeg", "theme"], #"--encoder: unknown encoder "ffmpeg". Known: avfoundation"#),
            (["--memory", "8G", "theme"], #"--memory "8G" is not a size of at least 1MB, <n>MB or <n>GB"#),
            (["theme", "/abs/doc.json", "base"], #"theme: unexpected argument "base""#),
            (["theme", "base"], #"theme: the document "base" is not an absolute path, <pack>/<name> or -, and paths are absolute"#),
            (["theme", "--nested", "clips[0]"], "theme: missing <document.json>"),
            (["theme", "--args", "/abs/args.json"], "theme: missing <document.json>"),
            (["frames-nowhere"], #"unknown command "frames-nowhere""#)
        ]
    )
    func stops(
        arguments: [String],
        message: String
    ) {
        // Given, When
        let code = sut.run(arguments)

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: \(message)\n")
        #expect(sut.standardOutput.isEmpty)
    }

    @Test("a resolved document has its theme and arguments written in, so --theme or --args with it stops")
    func stopsOnOptionsWithResolvedDocument() throws {
        // Given
        let document = try sut.write(#"{ "kind": "sequence", "resolved": "\#(FramesVersion.current)" }"#, named: "resolved.json")
        let arguments = try sut.write("{}", named: "args.json")

        // When
        let themed = sut.run(["--theme", "house/house", "timeline", document])
        let themedError = sut.standardError
        let argued = sut.run(["timeline", document, "--args", arguments])

        // Then
        #expect(themed == 1)
        #expect(argued == 1)
        #expect(themedError == "frames: top level (sequence): a resolved document has its theme and arguments written in, so it takes no --theme\n")
        #expect(sut.standardError == "frames: top level (sequence): a resolved document has its theme and arguments written in, so it takes no --args\n")
    }

    @Test("a document that is not a template takes no --args, and a template takes no --theme")
    func stopsOnArgumentsAndThemeMismatch() throws {
        // Given
        let document = try sut.write(##"{ "kind": "sequence", "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] }"##, named: "doc.json")
        let template = try sut.write(##"{ "kind": "sequence", "params": {}, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] }"##, named: "template.json")
        let arguments = try sut.write("{}", named: "args.json")

        // When
        let argued = sut.run(["timeline", document, "--args", arguments])
        let arguedError = sut.standardError
        let themed = sut.run(["--theme", "/abs/theme.json", "timeline", template])

        // Then
        #expect(argued == 1)
        #expect(themed == 1)
        #expect(arguedError == "frames: top level (sequence): the document declares no params, so it takes no arguments\n")
        #expect(sut.standardError == "frames: top level (sequence): a template resolves on the base theme and its own theme, so it takes no --theme\n")
    }

    @Test("timeline --nested prints the sequence nested at a place at a time on its own clock, and stops on a place that holds none")
    func reportsNestedSequence() throws {
        // Given
        let document = try sut.write(##"""
            { "kind": "sequence", "format": { "size": [200, 100] },
              "storyline": [ { "kind": "solid", "color": "#000000", "duration": 2 } ],
              "clips": [ { "id": "inner", "at": [0, 2], "kind": "media", "width": 100, "position": [50, 50],
                "media": { "kind": "sequence", "format": { "size": [100, 100] },
                  "storyline": [ { "id": "back", "kind": "solid", "color": "#FFFFFF", "duration": 3 } ] } } ] }
            """##, named: "doc.json")

        // When
        let code = sut.run(["timeline", document, "--nested", "clips[0]#inner", "--at", "2.5", "--json"])
        let output = sut.standardOutput
        let stopped = sut.run(["timeline", document, "--nested", "storyline[0]"])

        // Then
        #expect(code == 0)
        #expect(output.contains(#""time": 2.5"#))
        #expect(output.contains(#""place": "clips[0]#inner.media.storyline[0]#back""#))
        #expect(output.contains(#""clipTime": 2.5"#))
        #expect(stopped == 1)
        #expect(sut.standardError == "frames: --nested: no compound clip or template instance is at \"storyline[0]\"\n")
    }

    @Test("a pack's tool runs with the global options as written before its arguments, unchanged, and frames exits with its code")
    func runsTool() throws {
        // Given
        let program = try sut.addTool("autocut", in: try sut.addPack("studio"), script: Self.recordingScript + "exit 3\n")

        // When
        let code = sut.run(
            ["--theme", "house/house", "--shaper", "coretext", "studio/autocut", "/abs/doc.json", "--gap", "0.5", "-"],
            variables: ["FRAMES_TEST_RECORD": record]
        )

        // Then
        #expect(code == 3)
        #expect(try recorded() == [
            program.path, "--theme", "house/house", "--shaper", "coretext", "/abs/doc.json", "--gap", "0.5", "-"
        ])
        #expect(sut.standardOutput.isEmpty)
        #expect(sut.standardError.isEmpty)
    }

    @Test("a tool gets --help among its arguments unchanged, so its help is its own")
    func passesHelpToTool() throws {
        // Given
        let program = try sut.addTool("autocut", in: try sut.addPack("studio"), script: Self.recordingScript)

        // When
        let code = sut.run(["studio/autocut", "--help"], variables: ["FRAMES_TEST_RECORD": record])

        // Then
        #expect(code == 0)
        #expect(try recorded() == [program.path, "--help"])
        #expect(sut.standardOutput.isEmpty)
        #expect(sut.standardError.isEmpty)
    }

    @Test("a tool runs with FRAMES_EXECUTABLE set to the frames that runs it, whatever the environment gave, and the rest of the environment as given")
    func setsFramesExecutable() throws {
        // Given
        try sut.addTool(
            "autocut",
            in: try sut.addPack("studio"),
            script: "#!/bin/sh\nprintf '%s\\n' \"$FRAMES_EXECUTABLE\" \"$FRAMES_TEST_OTHER\" > \"$FRAMES_TEST_RECORD\"\n"
        )

        // When
        let code = sut.run(
            ["studio/autocut"],
            variables: ["FRAMES_TEST_RECORD": record, "FRAMES_EXECUTABLE": "/elsewhere/frames", "FRAMES_TEST_OTHER": "kept"]
        )

        // Then
        #expect(code == 0)
        #expect(try recorded() == [sut.executable.path, "kept"])
    }

    @Test("a tool of a shipped pack runs as one of an installed pack does")
    func runsShippedTool() throws {
        // Given
        let program = try sut.addTool(
            "autocut",
            in: sut.shipped.appendingPathComponent("frames", isDirectory: true),
            script: Self.recordingScript
        )

        // When
        let code = sut.run(["frames/autocut", "/abs/doc.json"], variables: ["FRAMES_TEST_RECORD": record])

        // Then
        #expect(code == 0)
        #expect(try recorded() == [program.path, "/abs/doc.json"])
    }

    @Test(
        "a command word with a / that finds no tool stops with the name hint, and nothing runs",
        arguments: [
            ("studio/autocat", #"unknown tool "studio/autocat". Did you mean "studio/autocut"? The pack "studio" holds the tools studio/autocut, studio/captions"#),
            ("studio/render", #"unknown tool "studio/render". The pack "studio" holds the tools studio/autocut, studio/captions"#),
            ("frames/autocut", #"unknown tool "frames/autocut". The pack "frames" holds no tools"#),
            ("nopack/autocut", #"unknown tool "nopack/autocut". There is no pack "nopack", and the packs are frames, studio"#),
            ("studio/autocut/more", #"unknown tool "studio/autocut/more". A tool is named <pack>/<name>"#),
            ("/abs/autocut", #"unknown tool "/abs/autocut". A tool is named <pack>/<name>"#)
        ]
    )
    func stopsOnUnknownTool(
        name: String,
        message: String
    ) throws {
        // Given
        let pack = try sut.addPack("studio")
        try sut.addTool("autocut", in: pack, script: Self.recordingScript)
        try sut.addTool("captions", in: pack, script: Self.recordingScript)

        // When
        let code = sut.run([name], variables: ["FRAMES_TEST_RECORD": record])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: \(message)\n")
        #expect(!FileManager.default.fileExists(atPath: record))
    }

    @Test("a word without a / is a command of frames, so a tool's bare name, and a frames-<name> on PATH, stop as an unknown command")
    func stopsOnBareToolName() throws {
        // Given
        let bin = URL(fileURLWithPath: sut.directory.file("path"), isDirectory: true)
        try sut.addTool("autocut", in: try sut.addPack("studio"), script: Self.recordingScript)
        let onPath = try sut.write(Self.recordingScript, to: bin.appendingPathComponent("frames-autocut"))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: onPath.path)

        // When
        let code = sut.run(["autocut"], variables: ["PATH": "\(bin.path):/usr/bin:/bin", "FRAMES_TEST_RECORD": record])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: unknown command \"autocut\"\n")
        #expect(!FileManager.default.fileExists(atPath: record))
    }

    @Test("a mistyped role name stops before a tool runs")
    func checksRolesBeforeTool() throws {
        // Given
        try sut.addTool("autocut", in: try sut.addPack("studio"), script: Self.recordingScript)

        // When
        let code = sut.run(["--decoder", "ffmpeg", "studio/autocut"], variables: ["FRAMES_TEST_RECORD": record])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: --decoder: unknown decoder \"ffmpeg\". Known: avfoundation, avfoundation-cpu\n")
        #expect(!FileManager.default.fileExists(atPath: record))
    }

    @Test("a tool whose pack is written for another frames, or whose tool.json does not hold, stops before it runs")
    func checksPackBeforeTool() throws {
        // Given
        let old = try sut.addPack("old", manifest: #"{ "engine": "^2.0" }"#)
        try sut.addTool("autocut", in: old, script: Self.recordingScript)
        let studio = try sut.addPack("studio")
        try sut.addTool("autocut", in: studio, script: Self.recordingScript)
        let manifest = studio.appendingPathComponent("tools/autocut/tool.json")
        try sut.write(#"{ "description": "cuts silence", "run": "autocut.sh", "version": "1.0.0" }"#, to: manifest)

        // When
        let unsupported = sut.run(["old/autocut"], variables: ["FRAMES_TEST_RECORD": record])
        let unsupportedError = sut.standardError
        let unchecked = sut.run(["studio/autocut"], variables: ["FRAMES_TEST_RECORD": record])

        // Then
        #expect(unsupported == 1)
        #expect(unchecked == 1)
        #expect(unsupportedError == "frames: \(old.appendingPathComponent("pack.json").path): engine (manifest): pack \"old\" is written for frames ^2.0, and this is frames \(FramesVersion.current)\n")
        #expect(sut.standardError == "frames: \(manifest.path): top level (tool): unknown key \"version\". Allowed: description, run\n")
        #expect(!FileManager.default.fileExists(atPath: record))
    }

    @Test("theme without a document prints the base theme as it is written")
    func printsTheme() {
        // Given, When
        let code = sut.run(["theme"])

        // Then
        #expect(code == 0)
        #expect(sut.standardOutput == BaseTheme.text + "\n")
    }

    // MARK: - Private
    private func recorded() throws -> [String] {
        try String(contentsOfFile: record, encoding: .utf8).split(separator: "\n").map(String.init)
    }
}
