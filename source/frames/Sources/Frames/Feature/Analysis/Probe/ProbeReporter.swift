//
//  ProbeReporter.swift
//  Frames
//
//  Created by JSilver on 11/17/26.
//

import Foundation

// Probes a media file, an image sequence directory or a page of a PDF through the decoder and reports it as `probe`
// prints it, and with `--frames` the media time of each of its frames. A file that is there but is no media stops with
// the decoder's reason, and a page with the reason its decoder refuses it. A PDF of more than one page with no page
// named reports its page count alone (FRAMES-23).
package struct ProbeReporter: Sendable {
    // MARK: - Property
    private let mediaFacts: any MediaFactProvider

    // MARK: - Initializer
    package init(mediaFacts: any MediaFactProvider) {
        self.mediaFacts = mediaFacts
    }

    // MARK: - Public
    package func report(
        of path: String,
        page: Int? = nil
    ) throws -> ProbeReport {
        if page == nil, isDirectory(path) {
            return ProbeReport(try imageSequence(at: path))
        }

        return try fileReport(of: path, page: page).probe
    }

    // The report `probe --frames` prints: the probe and the media time of each frame in order (FRAMES-23), a video's
    // timestamps on its presentation timeline, as the resolved document pins them, an image sequence's frame index /
    // `fps`, the rate `--fps` gives it, and 0 alone for a still and a page. A directory needs `fps` and a file takes none.
    package func framesReport(
        of path: String,
        page: Int? = nil,
        fps: Double? = nil
    ) throws -> ProbeFramesReport {
        switch try MediaArgument(path: path, fps: fps) {
        case let .imageSequence(directory, fps):
            if let page { throw AnalysisError.pageOfNonPDF(file: directory, page: page) }
            let probed = try imageSequence(at: directory)
            let sequence = ImageSequence(probed: probed, directory: directory, fps: fps)

            return ProbeFramesReport(probe: ProbeReport(probed), frameTimes: sequence.file.frameTimes)

        case let .file(file):
            return try fileReport(of: file, page: page)
        }
    }

    // MARK: - Private
    // The probe of a file, a page of a PDF or a PDF with no page named, with the media time of each of its frames: none
    // for sound and for a PDF of more than one page with no page named, which is no one medium.
    private func fileReport(
        of path: String,
        page: Int?
    ) throws -> ProbeFramesReport {
        switch try mediaFacts.commandPage(page, of: path) {
        case let .page(number):
            guard let probed = try mediaFacts.probedPage(number, of: path) else {
                throw AnalysisError.missingMedia(file: path)
            }

            return ProbeFramesReport(probe: ProbeReport(probed), frameTimes: [0])

        case let .unnamed(pageCount):
            return ProbeFramesReport(probe: ProbeReport(pageCount: pageCount), frameTimes: nil)

        case let .media(probed):
            let frameTimes: [Double]? = switch MediaFile(path: path, probed: probed).kind {
            case let .video(frameTimes, _, _, _), let .imageSequence(_, frameTimes, _, _, _):
                frameTimes

            case .still, .page:
                [0]

            case .sound:
                nil
            }

            return ProbeFramesReport(probe: ProbeReport(probed), frameTimes: frameTimes)

        case nil:
            throw AnalysisError.missingMedia(file: path)
        }
    }

    private func imageSequence(at directory: String) throws -> ProbedImageSequence {
        guard let sequence = try mediaFacts.probedImageSequence(at: directory) else {
            throw AnalysisError.missingMedia(file: directory)
        }

        return sequence
    }

    private func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
