//
//  TemporaryDirectory.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation

// A directory of a test's own in the system's temporary directory, removed with what it holds when it is released.
final class TemporaryDirectory {
    // MARK: - Property
    let url: URL

    var path: String {
        url.path
    }

    // MARK: - Initializer
    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tracking-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Public
    // An empty file at `name` in the directory, and its path.
    func file(_ name: String) -> String {
        let file = url.appendingPathComponent(name)
        FileManager.default.createFile(atPath: file.path, contents: Data())

        return file.path
    }

    // A directory at `name` in the directory, and its path.
    func directory(_ name: String) throws -> String {
        let directory = url.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        return directory.path
    }

    // The names of what the directory holds.
    func contents() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    }

    // MARK: - Private
}
