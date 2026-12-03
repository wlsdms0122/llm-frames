//
//  CommandArgumentTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/17/26.
//

import Testing

@testable import FramesCommand

// Each command's arguments stop before anything is read or written, naming the command and the option.
@Suite("CommandArgument Tests")
struct CommandArgumentTests {
    // MARK: - Property
    private let sut: TestShell

    // MARK: - Initializer
    init() throws {
        sut = try TestShell()
    }

    // MARK: - Test
    @Test("a missing, relative, mistyped or conflicting argument stops with its reason", arguments: [
        (["still", "/abs/doc.json", "-o", "/abs/still.png"], "still: missing --at <t>[,<t>...]"),
        (
            ["still", "/abs/doc.json", "--at", "0.5,x", "-o", "/abs/still.png"],
            #"still: --at "0.5,x" is not seconds separated by commas"#
        ),
        (["still", "/abs/doc.json", "--at", "0.5", "-o", "still.png"], #"still: -o "still.png" is not an absolute path, and paths are absolute"#),
        (["sheet", "/abs/doc.json"], "sheet: missing -o <out.png>"),
        (["sheet", "/abs/clip.mov", "-o", "/abs/sheet.png", "--cols", "two"], #"sheet: --cols "two" is not a whole number"#),
        (["sheet", "/abs/clip.mov", "-o", "/abs/sheet.png", "--step", "inf"], #"sheet: --step "inf" is not a number of seconds"#),
        (["extract", "/abs/clip.mov"], "extract: missing <outdir | ->"),
        (["extract", "/abs/clip.mov", "frames"], #"extract: <outdir | -> "frames" is not an absolute path, and paths are absolute"#),
        (
            ["extract", "/abs/clip.mov", "-", "--json"],
            "extract: --json names the files of a directory, and with - standard output holds the stream, whose pictures carry their own time and scale"
        ),
        (["probe"], "probe: missing <media>"),
        (["probe", "clip.mov"], #"probe: <media> "clip.mov" is not an absolute path, and paths are absolute"#),
        (["probe", "/abs/deck.pdf", "--page", "0"], #"probe: --page "0" is not a whole number from 1"#),
        (["probe", "/abs/clip.mov", "--frames"], "probe: --frames goes with --json, since the list of frame times is for programs"),
        (
            ["probe", "/abs/frames", "--fps", "30", "--json"],
            "probe: --fps goes with --frames, since it gives only the times of an image sequence's frames, and probe reports what the files hold"
        ),
        (["extract", "/abs/clip.mov", "/abs/frames", "--step", "frames"], #"extract: --step "frames" is not a number of seconds or frame"#),
        (
            ["extract", "/abs/clip.mov", "/abs/frames", "--color-space", "srgb-linear"],
            #"extract: --color-space "srgb-linear" is not one of srgb, display-p3, rec2020, rec709, rec2100-pq, rec2100-hlg. Did you mean "srgb"?"#
        ),
        (["extract", "/abs/deck.pdf", "/abs/frames", "--page", "1.5"], #"extract: --page "1.5" is not a whole number from 1"#),
        (["evaluate", "/abs/doc.json"], "evaluate: missing --at <t>"),
        (["evaluate", "/abs/doc.json", "--at", "soon"], #"evaluate: --at "soon" is not a number of seconds"#),
        (["locate", "/abs/doc.json", "--at", "0"], "locate: missing --point <x,y>"),
        (["locate", "/abs/doc.json", "--at", "0", "--point", "1"], #"locate: --point "1" is not x,y"#),
        (["transcode", "/abs/in.png"], "transcode: missing -o <out>"),
        (
            ["transcode", "/abs/in.png", "-o", "/abs/out.jpg", "--quality", "best"],
            #"transcode: --quality "best" is not one of high, medium, low"#
        ),
        (
            ["transcode", "/abs/in.png", "-o", "/abs/out.jpg", "--quality", "hgih"],
            #"transcode: --quality "hgih" is not one of high, medium, low. Did you mean "high"?"#
        ),
        (["transcode", "/abs/in.mov", "-o", "/abs/out.mp4", "--codec", "av1"], #"transcode: --codec "av1" is not one of h264, hevc"#),
        (["transcode", "/abs/in.png", "-o", "/abs/out.jpg", "--max", "1.5"], #"transcode: --max "1.5" is not a whole number"#),
        (["transcode", "/abs/in.pdf", "-o", "/abs/out.png", "--scale", "0"], #"transcode: --scale "0" is not a number above 0"#),
        (
            ["transcode", "/abs/in.png", "-o", "/abs/out.png", "--color-space", "srgb-linear"],
            #"transcode: --color-space "srgb-linear" is not one of srgb, display-p3, rec2020, rec709, rec2100-pq, rec2100-hlg. Did you mean "srgb"?"#
        )
    ] as [([String], String)])
    func stopsOnArgument(
        arguments: [String],
        reason: String
    ) {
        // Given, When
        let code = sut.run(arguments)

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: \(reason)\n")
        #expect(sut.standardOutput.isEmpty)
    }

    // MARK: - Private
}
