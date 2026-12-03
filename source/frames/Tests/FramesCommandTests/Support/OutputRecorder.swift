//
//  OutputRecorder.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/17/26.
//

import Foundation

@testable import FramesCommand

// Keeps what a command writes to standard output and standard error, so a test reads both after it runs. A stream of
// pictures goes to `streamDescriptor`, the null device unless a test gives its own.
final class OutputRecorder: @unchecked Sendable {
    // MARK: - Property
    var streamDescriptor: Int32
    private let nullDevice: FileHandle
    private let lock = NSLock()
    private var written = ""
    private var writtenError = ""

    var standardOutput: String {
        lock.withLock { written }
    }

    var standardError: String {
        lock.withLock { writtenError }
    }

    var output: CommandOutput {
        CommandOutput(
            standardOutput: { [self] text in lock.withLock { written += text } },
            standardError: { [self] text in lock.withLock { writtenError += text } },
            streamDescriptor: streamDescriptor
        )
    }

    // MARK: - Initializer
    init() {
        nullDevice = FileHandle(forWritingAtPath: "/dev/null")!
        streamDescriptor = nullDevice.fileDescriptor
    }

    // MARK: - Public
    func clear() {
        lock.withLock {
            written = ""
            writtenError = ""
        }
    }

    // MARK: - Private
}
