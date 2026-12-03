//
//  StandardErrorDrain.swift
//  ToolSupport
//
//  Created by JSilver on 11/28/26.
//

import Foundation

// What a command prints on standard error, read to its end on a thread of its own from when the drain is made, so a
// long message never fills the pipe and holds the command while the tool reads its standard output. The thread is
// made for the read, not taken from a pool that threads blocked on reading a pipe could fill. The text is written
// once, before the read leaves `group`, and read only after waiting on it.
final class StandardErrorDrain: @unchecked Sendable {
    // MARK: - Property
    private let group = DispatchGroup()
    private var printed = Data()

    // MARK: - Initializer
    init(_ handle: FileHandle) {
        group.enter()
        Thread { [self] in
            printed = handle.readDataToEndOfFile()
            group.leave()
        }.start()
    }

    // MARK: - Public
    // All the command printed, once it has closed its standard error, which it does at the latest when it exits.
    func text() -> String {
        group.wait()

        return String(decoding: printed, as: UTF8.self)
    }

    // MARK: - Private
}
