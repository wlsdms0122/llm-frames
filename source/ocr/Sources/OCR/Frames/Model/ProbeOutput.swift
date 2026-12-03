//
//  ProbeOutput.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

import ToolSupport

// The facts of `frames probe --json` this tool reads. Each is null where the medium does not have it: `kind` and
// `size` for a PDF of more than one page probed without `--page`, `size` for sound, `duration` for a still, a page and
// an image sequence, `pages` for anything but a PDF, and `frames` without `--frames`.
struct ProbeOutput: Equatable, Sendable {
    // MARK: - Property
    let kind: String?
    let size: [Double]?
    let duration: Double?
    let pages: Int?
    let frames: [Double]?

    // MARK: - Initializer
    init(
        kind: String?,
        size: [Double]?,
        duration: Double?,
        pages: Int?,
        frames: [Double]?
    ) {
        self.kind = kind
        self.size = size
        self.duration = duration
        self.pages = pages
        self.frames = frames
    }

    // The facts `output` holds, a fact missing taken as null, and one of another type stopping.
    init(_ output: JSONValue) throws {
        guard let object = output.objectValue else {
            throw RecognizeError.unreadableOutput(command: "probe", reason: "the output is no object")
        }

        self.init(
            kind: try Self.fact("kind", of: object, expected: "a string") { $0.stringValue },
            size: try Self.fact("size", of: object, expected: "a list of numbers", Self.numbers),
            duration: try Self.fact("duration", of: object, expected: "a number") { $0.numberValue },
            pages: try Self.fact("pages", of: object, expected: "a whole number") { value in
                value.numberValue.flatMap { Int(exactly: $0) }
            },
            frames: try Self.fact("frames", of: object, expected: "a list of numbers", Self.numbers)
        )
    }

    // MARK: - Public
    // MARK: - Private
    // The fact at `key`, nil where it is missing or null.
    private static func fact<Fact>(
        _ key: String,
        of object: JSONObject,
        expected: String,
        _ read: (JSONValue) -> Fact?
    ) throws -> Fact? {
        guard let value = object[key], value != .null else { return nil }
        guard let fact = read(value) else {
            throw RecognizeError.unreadableOutput(command: "probe", reason: "\(key) is not \(expected)")
        }

        return fact
    }

    private static func numbers(_ value: JSONValue) -> [Double]? {
        guard let elements = value.arrayValue else { return nil }
        let numbers = elements.compactMap(\.numberValue)

        return numbers.count == elements.count ? numbers : nil
    }
}
