//
//  ExportError.swift
//  Frames
//
//  Created by JSilver on 11/17/26.
//

package enum ExportError: Error, Equatable, CustomStringConvertible, Sendable {
    case missingMedia(path: String)
    case notVideo(path: String, kind: MediaKind)
    case noPicture(path: String)
    case rangeOfStill(path: String, kind: MediaKind)
    case colorSpaceOfDocument
    case noTime
    case endPastEnd(time: Double, end: Double, kind: String)
    case emptyRange(from: Double, to: Double)
    case nonPositiveStep(Double)
    case nonPositiveColumns(Int)
    case outputExtension(path: String)
    case unwritableDirectory(path: String)
    case unwritableStream(reason: String)

    // MARK: - Property
    package var description: String {
        switch self {
        case let .missingMedia(path):
            "\(quoted(path)): there is no such file"

        case let .notVideo(path, kind):
            "\(quoted(path)): the file is \(kind.rawValue), and a sheet lays out the frames of a video, an image "
                + "sequence or a document"

        case let .noPicture(path):
            "\(quoted(path)): the file is sound, which has no picture to write"

        case let .rangeOfStill(path, kind):
            "\(quoted(path)): the file is \(kind == .page ? "a page of a PDF" : "a still"), whose one picture is at time "
                + "0, so it takes no --from, --to or --step"

        case .colorSpaceOfDocument:
            "--color-space: a document's clips write their own colorSpace, so it names how a medium is read"

        case .noTime:
            "--at: no time is given"

        case let .endPastEnd(time, end, kind):
            "--to \(written(time)): past the end of the \(kind) at \(written(end))"

        case let .emptyRange(from, to):
            "--from \(written(from)) --to \(written(to)): the range holds no time, since --from is not before --to"

        case let .nonPositiveStep(step):
            "--step \(written(step)): a step is at least one microsecond long, or the range never ends"

        case let .nonPositiveColumns(columns):
            "--cols \(columns): a sheet has at least one column"

        case let .outputExtension(path):
            "\(quoted(path)): frames are drawn to a .png file"

        case let .unwritableDirectory(path):
            "\(quoted(path)): the directory for the frames cannot be made there"

        case let .unwritableStream(reason):
            "standard output: the stream of frames cannot be written: \(reason)"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
    private func quoted(_ string: String) -> String {
        JSONValue.string(string).written
    }

    private func written(_ time: Double) -> String {
        JSONValue.time(time).written
    }
}
