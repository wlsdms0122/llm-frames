//
//  TrackOptionsTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import Testing
@testable import Tracking

@Suite("TrackOptions Tests")
struct TrackOptionsTests {
    // MARK: - Property
    private let media = "/media/moving.mp4"

    // MARK: - Initializer
    // MARK: - Test
    @Test("the global options frames gives the tool come first and are kept for every frames command it runs")
    func keepsGlobalOptions() throws {
        // Given
        let arguments = ["--decoder", "avfoundation", "--memory", "2GB", media, "--tracker", "planar", "--at", "1", "--area", "[1, 2, 3, 4]"]

        // When
        let sut = try TrackOptions(arguments)

        // Then
        #expect(sut.globalArguments == ["--decoder", "avfoundation", "--memory", "2GB"])
        #expect(sut.media == media)
        #expect(sut.tracker == .planar)
        #expect(sut.time == 1)
        #expect(sut.target == .area("[1, 2, 3, 4]"))
        #expect(sut.end == nil && sut.fps == nil && sut.colorSpace == nil)
        #expect(sut.printed == .motion)
        #expect(sut.minimumConfidence == 0.91 && sut.belowConfidence == .continue)
    }

    @Test("options come in any order around the medium, and the tracker is point where none is named")
    func readsOptionsInAnyOrder() throws {
        // Given
        let arguments = [
            "--quad", "[[0, 0], [1, 0], [1, 1], [0, 1]]", "--to", "0.5", media, "--fps", "25", "--at", "2",
            "--print", "report", "--color-space", "rec709", "--min-confidence", "0.5", "--below-confidence", "stop"
        ]

        // When
        let sut = try TrackOptions(arguments)

        // Then
        #expect(sut.globalArguments.isEmpty)
        #expect(sut.target == .quad("[[0, 0], [1, 0], [1, 1], [0, 1]]"))
        #expect(sut.end == 0.5 && sut.fps == 25 && sut.time == 2 && sut.colorSpace == "rec709")
        #expect(sut.tracker == .point)
        #expect(sut.printed == .report)
        #expect(sut.minimumConfidence == 0.5 && sut.belowConfidence == .stop)
    }

    @Test(
        "a command line the tool cannot read stops, naming what is wrong",
        arguments: [
            ([String](), "missing <video | image sequence>"),
            (["--at", "1", "--area", "[1, 2, 3, 4]"], "missing <video | image sequence>"),
            (["/a.mp4", "/b.mp4", "--at", "1", "--area", "[1, 2, 3, 4]"], "unexpected argument \"/b.mp4\""),
            (["a.mp4", "--at", "1", "--area", "[1, 2, 3, 4]"], "<video | image sequence> \"a.mp4\" is not an absolute path, and paths are absolute"),
            (["/a.mp4", "--area", "[1, 2, 3, 4]"], "missing --at <t>"),
            (["/a.mp4", "--at", "1"], "missing --area <area> or --quad <quad>"),
            (["/a.mp4", "--at", "1", "--area", "[1, 2, 3, 4]", "--quad", "[]"], "--area and --quad are not given together"),
            (["/a.mp4", "--at", "x", "--area", "[1, 2, 3, 4]"], "--at \"x\" is not a number of seconds"),
            (["/a.mp4", "--at", "1", "--to", "nan", "--area", "[1, 2, 3, 4]"], "--to \"nan\" is not a number of seconds"),
            (["/a.mp4", "--at", "1", "--fps", "0", "--area", "[1, 2, 3, 4]"], "--fps \"0\" is not a number above 0"),
            (["/a.mp4", "--at", "1", "--area", "[1, 2, 3, 4]", "--tracker", "mocha"], "--tracker \"mocha\" is not one of point, planar"),
            (["/a.mp4", "--at", "1", "--area", "[1, 2, 3, 4]", "--print", "quad"], "--print \"quad\" is not one of motion, report"),
            (["/a.mp4", "--at", "1", "--area", "[1, 2, 3, 4]", "--min-confidence", "1.5"], "--min-confidence \"1.5\" is not a number from 0 to 1"),
            (["/a.mp4", "--at", "1", "--area", "[1, 2, 3, 4]", "--below-confidence", "hold"], "--below-confidence \"hold\" is not one of continue, stop"),
            (["/a.mp4", "--at", "1", "--at", "2", "--area", "[1, 2, 3, 4]"], "--at is given more than once"),
            (["/a.mp4", "--area", "[1, 2, 3, 4]", "--at"], "--at takes a value, <t>"),
            (["/a.mp4", "--at", "1", "--area", "[1, 2, 3, 4]", "--step", "frame"], "unknown option \"--step\". Allowed: --fps, --at, --area, --quad, --to, --color-space, --tracker, --min-confidence, --below-confidence, --print"),
            (["/a.mp4", "--memory", "2GB", "--at", "1", "--area", "[1, 2, 3, 4]"], "unknown option \"--memory\". Allowed: --fps, --at, --area, --quad, --to, --color-space, --tracker, --min-confidence, --below-confidence, --print")
        ]
    )
    func stopsOnCommandLine(arguments: [String], message: String) {
        // Given
        // When
        let error = #expect(throws: TrackError.self) { try TrackOptions(arguments) }

        // Then
        #expect(error?.description == message)
    }

    // MARK: - Private
}
