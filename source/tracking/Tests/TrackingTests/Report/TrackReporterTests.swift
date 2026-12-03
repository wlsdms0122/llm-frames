//
//  TrackReporterTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import Testing
@testable import Tracking

@Suite("TrackReporter Tests")
struct TrackReporterTests {
    // MARK: - Property
    private let medium = MediumFrames(
        frameTimes: [0, 0.25, 0.5, 0.75],
        picture: Rectangle(x: 0, y: 0, width: 640, height: 360),
        duration: 1
    )
    private let area = TrackTarget.area("[100, 100, 200, 40]")

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a time outside the medium stops, naming the option that gives it, and --to may be its end",
        arguments: [
            (-0.5, nil, #"--at: media second -0.5 is before the start of "FILE""#),
            (1, nil, #"--at: media second 1 is at or after the end of "FILE" at 1"#),
            (0.9999996, nil, #"--at: media second 0.9999996 is at or after the end of "FILE" at 1"#),
            (0.5, -0.1, #"--to: media second -0.1 is before the start of "FILE""#),
            (0.5, 1.5, #"--to: media second 1.5 is after the end of "FILE" at 1"#),
            (0.5, 1, #"--area: the tracker tracks the target on no frame of "FILE" from media second 0.5"#)
        ] as [(Double, Double?, String)]
    )
    func stopsOnTime(at time: Double, to end: Double?, message: String) throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("clip.mp4")
        let sut = TrackReporter(reader: StillMediaReader(.success(medium)))

        // When
        let error = #expect(throws: TrackError.self) {
            try sut.report(of: file, target: .area("[700, 100, 50, 50]"), at: time, to: end)
        }

        // Then
        let description = error?.description ?? ""
        #expect(description.hasPrefix(message.replacingOccurrences(of: "FILE", with: file)), "\(description)")
    }

    @Test(
        "an area that is not four numbers whose width and height are above 0 stops, naming --area or its item",
        arguments: [
            ("Total", "--area: line 1, column 1: "),
            ("[1, 2, 3]", "--area: a rect area is four numbers [x, y, w, h], found [1, 2, 3]"),
            (#"{"clip": "card"}"#, #"--area: a rect area is four numbers [x, y, w, h], found {"clip": "card"}"#),
            (#"[1, "2", 3, 4]"#, #"--area[1]: expected a number, found "2""#),
            ("[1, 2, true, 4]", "--area[2]: expected a number above 0, found true"),
            ("[1, 2, -3, 4]", "--area[2]: -3 is not above 0"),
            ("[1, 2, 3, 0]", "--area[3]: 0 is not above 0")
        ]
    )
    func stopsOnArea(area: String, message: String) throws {
        // Given
        let directory = try TemporaryDirectory()
        let sut = TrackReporter(reader: StillMediaReader(.success(medium)))

        // When
        let error = #expect(throws: (any Error).self) {
            try sut.report(of: directory.file("clip.mp4"), target: .area(area), at: 0.5)
        }

        // Then
        let description = error.map { String(describing: $0) } ?? ""
        #expect(description.hasPrefix(message), "\(description)")
    }

    @Test(
        "a quadrilateral that is not four points of two numbers, or not strictly convex, stops, naming --quad",
        arguments: [
            ("quad", "--quad: line 1, column 1: "),
            ("[[0, 0], [10, 0], [10, 10]]", "--quad: a quadrilateral is four points [x, y] of numbers"),
            ("[[0, 0], [10, 0], [10, 10], [0]]", "--quad: a quadrilateral is four points [x, y] of numbers"),
            (#"[[0, 0], [10, 0], [10, 10], [0, "10"]]"#, "--quad: a quadrilateral is four points [x, y] of numbers"),
            ("[0, 0, 10, 10]", "--quad: a quadrilateral is four points [x, y] of numbers"),
            ("[[0, 0], [10, 10], [10, 0], [0, 10]]", "--quad: the quadrilateral is not strictly convex, so it is no plane to track"),
            ("[[0, 0], [10, 0], [20, 0], [0, 10]]", "--quad: the quadrilateral is not strictly convex, so it is no plane to track")
        ]
    )
    func stopsOnQuad(quad: String, message: String) throws {
        // Given
        let directory = try TemporaryDirectory()
        let sut = TrackReporter(reader: StillMediaReader(.success(medium)))

        // When
        let error = #expect(throws: (any Error).self) {
            try sut.report(of: directory.file("clip.mp4"), target: .quad(quad), at: 0.5)
        }

        // Then
        let description = error.map { String(describing: $0) } ?? ""
        #expect(description.hasPrefix(message), "\(description)")
    }

    @Test(
        "a target with no part inside the picture is tracked on no frame and stops, naming its option, the medium and --at",
        arguments: [
            (TrackTarget.area("[700, 100, 50, 50]"), "--area"),
            (TrackTarget.quad("[[-90, 10], [-20, 10], [-20, 60], [-90, 60]]"), "--quad")
        ]
    )
    func stopsOnTargetNotTracked(target: TrackTarget, option: String) throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("clip.mp4")
        let sut = TrackReporter(reader: StillMediaReader(.success(medium)))

        // When
        let error = #expect(throws: TrackError.self) { try sut.report(of: file, target: target, at: 0.6) }

        // Then
        #expect(error == .targetNotTracked(option: option, time: 0.6, file: file))
        #expect(
            error?.description == "\(option): the tracker tracks the target on no frame of \"\(file)\" from media "
                + "second 0.6, since none of it lies inside the picture or the tracker loses it there"
        )
    }

    @Test("an absent medium, a rate on a file and an image sequence without one stop before the medium is read")
    func stopsOnMedia() throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("clip.mp4")
        let sequence = try directory.directory("frames")
        let absent = directory.url.appendingPathComponent("absent.mp4").path
        let sut = TrackReporter(reader: StillMediaReader(.failure(.framesUnset)))

        // When
        let errors = [
            (absent, nil),
            (file, 25),
            (sequence, nil)
        ].map { path, fps in
            #expect(throws: TrackError.self) { try sut.report(of: path, fps: fps, target: area, at: 0) }
        }

        // Then
        #expect(errors == [
            .absentMedia(file: absent),
            .rateOfFile(file: file),
            .imageSequenceWithoutRate(directory: sequence)
        ])
        #expect(errors[0]?.description == "media \"\(absent)\" is not there")
    }

    @Test("what the media reader stops with stops the report, before any time is checked")
    func stopsWithReader() throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("card.png")
        let sut = TrackReporter(reader: StillMediaReader(.failure(.notVideo(file: file, kind: "a still"))))

        // When
        let error = #expect(throws: TrackError.self) { try sut.report(of: file, target: area, at: 5) }

        // Then
        #expect(
            error?.description
                == "media \"\(file)\" is a still, and only a video or an image sequence has frames to track"
        )
    }

    // MARK: - Private
}
