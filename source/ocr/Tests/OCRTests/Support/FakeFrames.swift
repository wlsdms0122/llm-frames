//
//  FakeFrames.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation

// A shell script that answers the two frames commands the tool runs, for a test of how the tool reads a medium
// through frames. `probe` prints `probe`, and `extract` writes `stream` to standard output, or with `failure` prints
// `frames: <failure>` on standard error and exits with 1 before it writes any. It ignores SIGPIPE, as extract does.
// Each command's arguments are kept, and each `extract` that exits leaves a line `ended` counts. Its directory is
// removed when it is released.
final class FakeFrames {
    // MARK: - Property
    let executable: String

    // The arguments of each command run, in turn, the command first.
    var commands: [[String]] {
        lines(of: "commands.txt").map { $0.split(separator: "\t").map(String.init) }
    }

    // The `extract` runs that have exited.
    var ended: Int {
        lines(of: "ended.txt").count
    }

    private let directory: URL

    // MARK: - Initializer
    init(
        probe: String,
        stream: Data,
        failure: String? = nil
    ) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ocr-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(probe.utf8).write(to: directory.appendingPathComponent("probe.json"))
        try stream.write(to: directory.appendingPathComponent("stream.pam"))
        if let failure {
            try Data("frames: \(failure)\n".utf8).write(to: directory.appendingPathComponent("failure.txt"))
        }

        let script = directory.appendingPathComponent("frames")
        try Data(Self.script(in: directory.path).utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        executable = script.path
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Public
    // MARK: - Private
    private static func script(in directory: String) -> String {
        #"""
        #!/bin/sh
        trap '' PIPE
        state='\#(directory)'
        (IFS="$(printf '\t')"; echo "$*") >> "$state/commands.txt"
        case $1 in
        probe)
            cat "$state/probe.json"
            ;;
        extract)
            if [ -f "$state/failure.txt" ]; then
                cat "$state/failure.txt" >&2
                echo ended >> "$state/ended.txt"
                exit 1
            fi
            cat "$state/stream.pam" 2> /dev/null
            echo ended >> "$state/ended.txt"
            ;;
        *)
            echo "frames: unknown command $1" >&2
            exit 1
            ;;
        esac
        """#
    }

    private func lines(of name: String) -> [String] {
        let text = (try? String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)) ?? ""

        return text.split(separator: "\n").map(String.init)
    }
}
