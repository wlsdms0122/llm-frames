//
//  MediumReaderTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import Testing
import ToolSupport

@testable import OCR

@Suite("MediumReader Tests")
struct MediumReaderTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a file is probed with its page, and an image sequence with its frames at the rate --fps gives")
    func asksProbe() throws {
        // Given
        let sut = MediumReader()

        // When
        let file = try sut.probeArguments(of: "/abs/deck.pdf", isDirectory: false, fps: nil, page: 2)
        let sequence = try sut.probeArguments(of: "/abs/frames", isDirectory: true, fps: 23.976, page: nil)

        // Then
        #expect(file == ["/abs/deck.pdf", "--page", "2", "--json"])
        #expect(sequence == ["/abs/frames", "--frames", "--fps", "23.976", "--json"])
    }

    @Test(
        "a rate on a file, an image sequence without a rate and a page of one stop before frames runs",
        arguments: [
            (false, 24.0, nil, #"--fps: media "/abs/m" is no image sequence directory, and a file gives its own rate"#),
            (
                true,
                nil,
                nil,
                #"media "/abs/m" is an image sequence, whose files give no rate, so --fps gives it, as its media form's fps does"#
            ),
            (true, 24, 1, #"--page: media "/abs/m" is not a PDF, so it has no page 1"#)
        ] as [(Bool, Double?, Int?, String)]
    )
    func refusesProbe(
        isDirectory: Bool,
        fps: Double?,
        page: Int?,
        message: String
    ) {
        // Given
        let sut = MediumReader()

        // When
        let error = #expect(throws: RecognizeError.self) {
            try sut.probeArguments(of: "/abs/m", isDirectory: isDirectory, fps: fps, page: page)
        }

        // Then
        #expect(error?.description == message)
    }

    @Test("an image and a page are stills, a video plays for its duration and an image sequence for its frames")
    func readsMedium() throws {
        // Given
        let sut = MediumReader()

        // When
        let image = try sut.medium(from: probe(#"{"kind": "image", "size": [400, 300]}"#), of: "/abs/m", fps: nil)
        let page = try sut.medium(
            from: probe(#"{"kind": "page", "size": [595.2756, 841.8898], "pages": 2}"#),
            of: "/abs/m",
            fps: nil
        )
        let video = try sut.medium(
            from: probe(#"{"kind": "video", "size": [1920, 1080], "duration": 6.006}"#),
            of: "/abs/m",
            fps: nil
        )
        let sequence = try sut.medium(
            from: probe(#"{"kind": "imageSequence", "size": [64, 48], "frames": [0, 0.5, 1, 1.5, 2]}"#),
            of: "/abs/m",
            fps: 2
        )

        // Then
        #expect(image == Medium(size: Size(width: 400, height: 300), kind: .still))
        #expect(page == Medium(size: Size(width: 595.2756, height: 841.8898), kind: .still))
        #expect(video == Medium(size: Size(width: 1920, height: 1080), kind: .timed(duration: 6.006)))
        #expect(sequence == Medium(size: Size(width: 64, height: 48), kind: .timed(duration: 2.5)))
    }

    @Test(
        "a PDF of several pages without --page and sound stop",
        arguments: [
            (
                #"{"kind": null, "size": null, "pages": 3}"#,
                #"media "/abs/m" is a PDF of 3 pages, more than one picture, so --page names the page"#
            ),
            (#"{"kind": "audio", "size": null, "duration": 2}"#, #"media "/abs/m" is sound, so it has no picture to read"#)
        ]
    )
    func refusesMedium(
        output: String,
        message: String
    ) {
        // Given
        let sut = MediumReader()

        // When
        let error = #expect(throws: RecognizeError.self) {
            try sut.medium(from: probe(output), of: "/abs/m", fps: nil)
        }

        // Then
        #expect(error?.description == message)
    }

    // MARK: - Private
    private func probe(_ text: String) throws -> ProbeOutput {
        try ProbeOutput(JSONReader().read(text))
    }
}
