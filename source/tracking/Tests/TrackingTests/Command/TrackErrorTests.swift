//
//  TrackErrorTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/30/26.
//

import Testing
import ToolSupport
@testable import Tracking

@Suite("TrackError Tests")
struct TrackErrorTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a frames command that gives the tool nothing it reads is printed in the tool's words",
        arguments: [
            (FramesError.unstartable(path: "/abs/frames", reason: "no such file"),
             #"FRAMES_EXECUTABLE "/abs/frames" cannot be run: no such file"#),
            (FramesError.failed(command: "extract", reason: "exit 137"), "frames extract stopped: exit 137"),
            (FramesError.unreadableOutput(command: "probe", reason: "line 1, column 1: unexpected end of input"),
             "frames probe printed what the tool does not read: line 1, column 1: unexpected end of input"),
            (FramesError.malformedStream(reason: "a picture without its # time"),
             "frames extract printed what the tool does not read: a picture without its # time"),
            (FramesError.unreadableStream(reason: "Bad file descriptor"),
             "frames extract printed what the tool does not read: its picture stream cannot be read: Bad file "
                + "descriptor")
        ]
    )
    func describesFramesError(error: FramesError, message: String) {
        // Given
        let sut = TrackError(error)

        // When
        let description = sut.description

        // Then
        #expect(description == message)
    }

    // MARK: - Private
}
