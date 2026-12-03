//
//  FramesProcess.swift
//  ToolSupport
//
//  Created by JSilver on 11/28/26.
//

import Foundation

// One run of a frames command, started when it is made. Its standard output is a pipe the tool reads, and its
// standard error is drained whole, so a message of any length never holds it. Let go of, it closes its end of the
// output and waits for the command, so no command the tool starts outlives it: `extract -` that finds its reader gone
// writes nothing more and exits with 0 (FRAMES-23 The picture stream).
public final class FramesProcess {
    // MARK: - Property
    private static let prefix = "frames: "

    // The read end of the command's standard output.
    public let output: FileHandle

    private let command: String
    private let process: Process
    private let error: StandardErrorDrain
    private var isOutputOpen = true

    // MARK: - Initializer
    // `arguments` are all frames is given, `command` among them, which a message names.
    init(
        executable: String,
        arguments: [String],
        command: String
    ) throws {
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        do {
            try process.run()
        } catch {
            throw FramesError.unstartable(path: executable, reason: error.localizedDescription)
        }

        self.output = outputPipe.fileHandleForReading
        self.command = command
        self.process = process
        self.error = StandardErrorDrain(errorPipe.fileHandleForReading)
    }

    deinit {
        close()
    }

    // MARK: - Public
    // Closes the output and waits for the command, and stops where the command failed with what frames printed, on one
    // line, its `frames: ` and the command's name taken off, since the error names the command.
    public func finish() throws {
        close()
        // A frames ended by a signal exits as a shell reports it, 128 plus the signal.
        let status = process.terminationReason == .uncaughtSignal
            ? 128 + process.terminationStatus
            : process.terminationStatus
        guard status == 0 else {
            throw FramesError.failed(command: command, reason: reason(in: error.text(), status: status))
        }
    }

    // MARK: - Private
    // Closes the output, so a command still writing finds no reader, and waits for the command to exit, whatever its
    // status, which a tool that has stopped on a failure of its own or has every picture it reads does not judge.
    private func close() {
        if isOutputOpen {
            try? output.close()
            isOutputOpen = false
        }
        process.waitUntilExit()
    }

    // A message of more than one line is joined into one, since the tool prints its error as one line.
    private func reason(
        in text: String,
        status: Int32
    ) -> String {
        let printed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !printed.isEmpty else { return "exit \(status)" }

        let message = printed.hasPrefix(Self.prefix) ? String(printed.dropFirst(Self.prefix.count)) : printed
        let commandPrefix = "\(command): "
        let reason = message.hasPrefix(commandPrefix) ? String(message.dropFirst(commandPrefix.count)) : message

        return reason.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
