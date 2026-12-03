//
//  FramesRunner.swift
//  ToolSupport
//
//  Created by JSilver on 11/28/26.
//

import Foundation

// Runs the frames executable `FRAMES_EXECUTABLE` names, which frames sets to itself when it runs the tool (FRAMES-25
// Tools), so the tool and the commands it runs are one frames. Each command is given the global options frames was
// given before the tool's name.
public struct FramesRunner: Sendable {
    // MARK: - Property
    public static let executableVariable = "FRAMES_EXECUTABLE"

    private let executable: String
    private let globalOptions: [String]

    // MARK: - Initializer
    public init(
        executable: String,
        globalOptions: [String]
    ) {
        self.executable = executable
        self.globalOptions = globalOptions
    }

    // MARK: - Public
    // The machine output frames prints for `command` with `arguments`, read as JSON.
    public func machineOutput(
        _ command: String,
        _ arguments: [String]
    ) throws -> JSONValue {
        let process = try start(command, arguments)
        let output = process.output.readDataToEndOfFile()
        try process.finish()
        do {
            return try JSONReader().read(output)
        } catch {
            throw FramesError.unreadableOutput(command: command, reason: "\(error)")
        }
    }

    // `command` with `arguments`, started, its standard output for the caller to read.
    public func start(
        _ command: String,
        _ arguments: [String]
    ) throws -> FramesProcess {
        try FramesProcess(executable: executable, arguments: globalOptions + [command] + arguments, command: command)
    }

    // MARK: - Private
}
