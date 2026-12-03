//
//  MediumReader.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

import ToolSupport

// Asks `frames probe` what the medium is and stops on one this tool does not read. A directory is an image sequence,
// read as a video at the rate `--fps` gives it, and its duration is its frame count over that rate. A page of a PDF is
// the page `--page` names, or the one page of a PDF of one page, a still of its size in points.
struct MediumReader: Sendable {
    // MARK: - Property
    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // The arguments after `probe` of the probe that gives the facts of `path`, after the checks of `--fps` and
    // `--page` that need only whether it is a directory.
    func probeArguments(
        of path: String,
        isDirectory: Bool,
        fps: Double?,
        page: Int?
    ) throws -> [String] {
        let number = JSONWriter().number
        guard isDirectory else {
            if fps != nil { throw RecognizeError.rateOfFile(file: path) }

            return [path] + (page.map { ["--page", "\($0)"] } ?? []) + ["--json"]
        }
        guard let fps else { throw RecognizeError.imageSequenceWithoutRate(directory: path) }
        if let page { throw RecognizeError.pageOfNonPDF(file: path, page: page) }

        return [path, "--frames", "--fps", number(fps), "--json"]
    }

    // The medium the probe output of `path` describes, `fps` the rate an image sequence is read at, which
    // `probeArguments` requires of one.
    func medium(
        from probe: ProbeOutput,
        of path: String,
        fps: Double?
    ) throws -> Medium {
        if probe.kind == nil, let pages = probe.pages, pages > 1 {
            throw RecognizeError.unnamedPage(file: path, pageCount: pages)
        }
        guard let size = probe.size, size.count == 2, probe.kind != "audio" else {
            throw RecognizeError.noPicture(file: path)
        }
        let picture = Size(width: size[0], height: size[1])

        switch probe.kind {
        case "imageSequence":
            guard let frames = probe.frames, let fps else {
                throw RecognizeError.unreadableOutput(command: "probe", reason: "an image sequence without its frames")
            }
            return Medium(size: picture, kind: .timed(duration: Double(frames.count) / fps))

        case "video":
            guard let duration = probe.duration else {
                throw RecognizeError.unreadableOutput(command: "probe", reason: "a video without its duration")
            }
            return Medium(size: picture, kind: .timed(duration: duration))

        default:
            return Medium(size: picture, kind: .still)
        }
    }

    // MARK: - Private
}
