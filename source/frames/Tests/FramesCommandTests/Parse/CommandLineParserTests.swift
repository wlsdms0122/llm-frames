//
//  CommandLineParserTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/17/26.
//

import Testing

@testable import FramesCommand

@Suite("CommandLineParser Tests")
struct CommandLineParserTests {
    // MARK: - Property
    private let sut = CommandLineParser()

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "the global options come before the command, kept as written, and everything after its name is its own",
        arguments: [
            ([], Invocation.usage),
            (["--theme", "house/house"], .usage),
            (["--version"], .version),
            (["--decoder", "avfoundation", "--version"], .version),
            (["--help"], .help(options: .none)),
            (
                ["render", "/abs/doc.json", "-o", "/abs/out.mov"],
                .command(name: "render", arguments: ["/abs/doc.json", "-o", "/abs/out.mov"], options: .none)
            ),
            (
                ["--theme", "house/house", "--shaper", "coretext", "timeline", "-", "--json"],
                .command(
                    name: "timeline",
                    arguments: ["-", "--json"],
                    options: GlobalOptions(
                        theme: "house/house",
                        decoder: nil,
                        renderer: nil,
                        mixer: nil,
                        encoder: nil,
                        shaper: "coretext",
                        memory: nil,
                        written: ["--theme", "house/house", "--shaper", "coretext"]
                    )
                )
            ),
            (
                ["--renderer", "metal", "autocut", "--renderer", "other"],
                .command(
                    name: "autocut",
                    arguments: ["--renderer", "other"],
                    options: GlobalOptions(
                        theme: nil,
                        decoder: nil,
                        renderer: "metal",
                        mixer: nil,
                        encoder: nil,
                        shaper: nil,
                        memory: nil,
                        written: ["--renderer", "metal"]
                    )
                )
            )
        ]
    )
    func parsesCommandLine(
        arguments: [String],
        invocation: Invocation
    ) throws {
        // Given, When
        let parsed = try sut.parse(arguments)

        // Then
        #expect(parsed == invocation)
    }

    @Test(
        "an unknown global option, a missing value, a repeated option and arguments after --version or --help stop",
        arguments: [
            (
                ["--fps", "30", "render"],
                #"unknown option "--fps". Allowed: --theme, --decoder, --renderer, --mixer, --encoder, --shaper, --memory, --version, --help"#
            ),
            (
                ["--shapr", "coretext", "probe"],
                #"unknown option "--shapr". Allowed: --theme, --decoder, --renderer, --mixer, --encoder, --shaper, --memory, --version, --help. Did you mean "--shaper"?"#
            ),
            (["--theme"], "--theme takes a value, <pack/name | /abs/theme.json>"),
            (["--memory", "6gb", "probe"], #"--memory "6gb" is not a size of at least 1MB, <n>MB or <n>GB"#),
            (["--memory", "6 GB", "probe"], #"--memory "6 GB" is not a size of at least 1MB, <n>MB or <n>GB"#),
            (["--memory", "0.5MB", "probe"], #"--memory "0.5MB" is not a size of at least 1MB, <n>MB or <n>GB"#),
            (["--memory", "6TB", "probe"], #"--memory "6TB" is not a size of at least 1MB, <n>MB or <n>GB"#),
            (["--shaper", "coretext", "--shaper", "coretext", "probe"], "--shaper is given more than once"),
            (["--version", "now"], #"--version takes no arguments, found "now""#),
            (["--help", "render"], #"--help takes no arguments, found "render". A command's help is frames <command> --help"#)
        ]
    )
    func stopsOnBadCommandLine(
        arguments: [String],
        message: String
    ) {
        // Given, When, Then
        let error = #expect(throws: CommandError.self) { try sut.parse(arguments) }
        #expect(error?.description == message)
    }

    @Test("--memory takes a size in MB or GB of 2^20 and 2^30 bytes")
    func parsesMemory() throws {
        // Given, When
        let sizes = try ["6GB", "1.5GB", "512MB", "1MB"].map { size in
            guard case let .command(_, _, options) = try sut.parse(["--memory", size, "probe", "/abs/a.mov"]) else {
                return nil as Int?
            }
            return options.memory?.bytes
        }

        // Then
        #expect(sizes == [6 << 30, 3 << 29, 512 << 20, 1 << 20])
    }

    // MARK: - Private
}
