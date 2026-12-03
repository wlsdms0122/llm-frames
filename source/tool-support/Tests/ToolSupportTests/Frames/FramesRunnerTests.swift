//
//  FramesRunnerTests.swift
//  ToolSupportTests
//
//  Created by JSilver on 11/30/26.
//

import Foundation
import Testing
@testable import ToolSupport

@Suite("FramesRunner Tests")
struct FramesRunnerTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a command is given the global options first, and its machine output is read as JSON")
    func readsMachineOutput() throws {
        // Given
        let frames = try script(#"echo "{\"arguments\": \"$*\"}""#)
        defer { try? FileManager.default.removeItem(atPath: frames) }
        let sut = FramesRunner(executable: frames, globalOptions: ["--theme", "plain"])

        // When
        let output = try sut.machineOutput("probe", ["/abs/clip.mov", "--json"])

        // Then
        #expect(output.objectValue?["arguments"] == .string("--theme plain probe /abs/clip.mov --json"))
    }

    @Test("a command that fails stops with what frames printed on one line, without frames: and the command's name")
    func stopsWithMessage() throws {
        // Given
        let frames = try script(#"printf 'frames: extract: the decoder\n  refuses the clip\n' >&2; exit 1"#)
        defer { try? FileManager.default.removeItem(atPath: frames) }
        let sut = FramesRunner(executable: frames, globalOptions: [])

        // When
        let error = #expect(throws: FramesError.self) { try sut.start("extract", []).finish() }

        // Then
        #expect(error == .failed(command: "extract", reason: "the decoder refuses the clip"))
    }

    @Test(
        "a command that fails and prints nothing stops with its exit status, 128 plus the signal that ended it",
        arguments: [("exit 3", "exit 3"), ("kill -9 $$", "exit 137")]
    )
    func stopsWithStatus(body: String, reason: String) throws {
        // Given
        let frames = try script(body)
        defer { try? FileManager.default.removeItem(atPath: frames) }
        let sut = FramesRunner(executable: frames, globalOptions: [])

        // When
        let error = #expect(throws: FramesError.self) { try sut.start("extract", []).finish() }

        // Then
        #expect(error == .failed(command: "extract", reason: reason))
    }

    @Test("machine output that is no JSON text stops, naming the command and where the text goes wrong")
    func stopsOnUnreadableOutput() throws {
        // Given
        let frames = try script("echo '{'")
        defer { try? FileManager.default.removeItem(atPath: frames) }
        let sut = FramesRunner(executable: frames, globalOptions: [])

        // When
        let error = #expect(throws: FramesError.self) { try sut.machineOutput("probe", []) }

        // Then
        #expect(error == .unreadableOutput(command: "probe", reason: "line 2, column 1: expected a key in quotes"))
    }

    @Test("an executable that cannot be started stops, naming its path")
    func stopsOnUnstartableExecutable() throws {
        // Given
        let sut = FramesRunner(executable: "/nonexistent/frames", globalOptions: [])

        // When
        let error = #expect(throws: FramesError.self) { try sut.start("probe", []) }

        // Then
        guard case let .unstartable(path, reason) = error else {
            Issue.record("expected an unstartable executable, found \(String(describing: error))")
            return
        }
        #expect(path == "/nonexistent/frames")
        #expect(!reason.isEmpty)
    }

    // MARK: - Private
    // A shell script standing in for frames that runs `body`, at a path of its own.
    private func script(_ body: String) throws -> String {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("tool-support-tests-\(UUID().uuidString)").path
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: URL(fileURLWithPath: path))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)

        return path
    }
}
