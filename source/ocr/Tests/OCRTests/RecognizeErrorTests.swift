//
//  RecognizeErrorTests.swift
//  OCRTests
//
//  Created by JSilver on 11/30/26.
//

import Testing
import ToolSupport

@testable import OCR

@Suite("RecognizeError Tests")
struct RecognizeErrorTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a frames command that gives the tool nothing it reads is printed in the tool's words",
        arguments: [
            (FramesError.unstartable(path: "/abs/frames", reason: "no such file"),
             #"frames at "/abs/frames" cannot be run: no such file"#),
            (FramesError.failed(command: "extract", reason: "exit 137"), "frames extract: exit 137"),
            (FramesError.unreadableOutput(command: "probe", reason: "line 1, column 1: unexpected end of input"),
             "frames probe --json printed no machine output this tool reads: line 1, column 1: unexpected end of "
                + "input"),
            (FramesError.malformedStream(reason: "a picture without its # time"),
             "frames extract - wrote no picture stream this tool reads: a picture without its # time"),
            (FramesError.unreadableStream(reason: "Bad file descriptor"),
             "frames extract - wrote no picture stream this tool reads: its standard output cannot be read: Bad file "
                + "descriptor")
        ]
    )
    func describesFramesError(error: FramesError, message: String) {
        // Given
        let sut = RecognizeError(error)

        // When
        let description = sut.description

        // Then
        #expect(description == message)
    }

    // MARK: - Private
}
