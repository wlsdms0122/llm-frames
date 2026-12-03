//
//  RecognizerTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation
import Testing
import ToolSupport

@testable import OCR

@Suite("Recognizer Tests", .serialized)
struct RecognizerTests {
    // MARK: - Property
    private let clip = Medium(size: Size(width: 400, height: 300), kind: .timed(duration: 1))
    private let still = #"{"probe": "0.1.0", "kind": "image", "size": [320, 100]}"#
    private let maker = PictureMaker()

    // MARK: - Initializer
    // MARK: - Test
    @Test("frames extract is asked for its picture stream on standard output, with the medium's options")
    func asksExtractForStream() {
        // Given
        let frames = FramesRunner(executable: "/abs/frames", globalOptions: [])
        let sut = Recognizer(frames: frames)
        let options = RecognizeOptions(media: "/abs/clip.mov", selection: .at(0.5), colorSpace: "rec709")

        // When
        let arguments = sut.extractArguments(options, medium: clip)

        // Then
        #expect(arguments == [
            "/abs/clip.mov", "-", "--from", "0.5", "--step", "1", "--color-space", "rec709"
        ])
    }

    @Test("a picture is read from the stream, and its lines divided by the scale it carries")
    func readsStream() throws {
        // Given
        let pixels = maker.premultiplied(
            width: 640,
            height: 200,
            background: [1, 1, 1, 1],
            texts: [("HELLO WORLD", 48, CGPoint(x: 40, y: 120))]
        )
        let stream = maker.pam(of: pixels, width: 640, height: 200, scale: 2)
        let frames = try FakeFrames(probe: still, stream: stream)
        let sut = Recognizer(frames: FramesRunner(executable: frames.executable, globalOptions: []))

        // When
        let report = try sut.report(of: RecognizeOptions(media: "/abs/card.png"))

        // Then
        let line = try #require(report.frames.first?.lines.first)
        #expect(report.frames.map(\.time) == [0])
        #expect(line.text == "HELLO WORLD")
        #expect(abs(line.rectangle.x - 20) < 4)
        #expect(frames.commands.map(\.first) == ["probe", "extract"])
        #expect(frames.ended == 1)
    }

    @Test("a stream of more pictures than the times asked stops, naming both counts")
    func stopsOnPictureCount() throws {
        // Given
        let pixels = maker.premultiplied(width: 32, height: 16, background: [1, 1, 1, 1], texts: [])
        let picture = maker.pam(of: pixels, width: 32, height: 16)
        let frames = try FakeFrames(probe: still, stream: picture + picture)
        let sut = Recognizer(frames: FramesRunner(executable: frames.executable, globalOptions: []))

        // When
        let error = #expect(throws: RecognizeError.self) {
            try sut.report(of: RecognizeOptions(media: "/abs/card.png"))
        }

        // Then
        #expect(error == .pictureCount(file: "/abs/card.png", asked: 1, written: 2))
    }

    @Test("an extract that fails stops with all it printed, however long, and nothing left running")
    func stopsOnExtractFailure() throws {
        // Given
        let message = String(repeating: "the decoder refuses the card", count: 10_000)
        let frames = try FakeFrames(probe: still, stream: Data(), failure: message)
        let sut = Recognizer(frames: FramesRunner(executable: frames.executable, globalOptions: []))

        // When
        let error = #expect(throws: FramesError.self) {
            try sut.report(of: RecognizeOptions(media: "/abs/card.png"))
        }

        // Then
        #expect(error == .failed(command: "extract", reason: message))
        #expect(frames.ended == 1)
    }

    // MARK: - Private
}
