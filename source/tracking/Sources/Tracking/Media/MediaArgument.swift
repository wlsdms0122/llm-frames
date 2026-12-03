//
//  MediaArgument.swift
//  Tracking
//
//  Created by JSilver on 11/17/26.
//

import Foundation
import ToolSupport

// The medium the tool tracks a target in: a video file, or an image sequence named by its directory and read at the
// rate `--fps` gives it, as its media form's `fps` does.
enum MediaArgument: Equatable, Sendable {
    case file(String)
    case imageSequence(directory: String, fps: Double)

    // MARK: - Property
    var path: String {
        switch self {
        case let .file(path):
            path

        case let .imageSequence(directory, _):
            directory
        }
    }

    // The options frames' `probe` and `extract` take for it after its path.
    var rateOptions: [String] {
        switch self {
        case .file:
            []

        case let .imageSequence(_, fps):
            ["--fps", JSONWriter().number(fps)]
        }
    }

    // MARK: - Initializer
    init(
        path: String,
        fps: Double?
    ) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            throw TrackError.absentMedia(file: path)
        }
        guard isDirectory.boolValue else {
            guard fps == nil else { throw TrackError.rateOfFile(file: path) }

            self = .file(path)
            return
        }
        guard let fps else { throw TrackError.imageSequenceWithoutRate(directory: path) }

        self = .imageSequence(directory: path, fps: fps)
    }

    // MARK: - Public
    // MARK: - Private
}
