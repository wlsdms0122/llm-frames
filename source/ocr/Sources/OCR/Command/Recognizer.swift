//
//  Recognizer.swift
//  OCR
//
//  Created by JSilver on 11/17/26.
//

import Foundation
import ToolSupport

// Recognises the lines of a still or of the frames of a video or an image sequence and reports them in reading order,
// the order a text request's `nth` counts them in. It learns the medium from `frames probe`, checks the times asked
// against it, and reads the pictures from the picture stream of one `frames extract -` (FRAMES-23 The picture stream),
// each the frame shown at a media time, read in the colour space `--color-space` names where it names one, a page
// drawn over white at the scale extract gives, which the lines are divided by so they lie in the page's points. Each
// picture is recognised as it is read and let go of, so the tool holds one picture at a time over a range however
// long, and the stream is read to its end, so a count of pictures other than the times asked stops.
struct Recognizer: Sendable {
    // MARK: - Property
    private let frames: FramesRunner
    private let mediumReader = MediumReader()
    private let frameTimes = FrameTimes()
    private let pictureReader = PictureReader()
    private let order = ReadingOrder()

    // MARK: - Initializer
    init(frames: FramesRunner) {
        self.frames = frames
    }

    // MARK: - Public
    func report(of options: RecognizeOptions) throws -> RecognitionReport {
        let path = options.media
        var isDirectory: ObjCBool = false
        let isSequence = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && isDirectory.boolValue
        let probeArguments = try mediumReader.probeArguments(
            of: path,
            isDirectory: isSequence,
            fps: options.fps,
            page: options.page
        )
        let probe = try ProbeOutput(frames.machineOutput("probe", probeArguments))
        let medium = try mediumReader.medium(from: probe, of: path, fps: options.fps)
        let times = try frameTimes.times(options.selection, of: medium, file: path)
        let recognizer = try VisionRecognizer(languages: options.languages)

        let extract = try frames.start("extract", extractArguments(options, medium: medium))
        let stream = PictureStreamReader(descriptor: extract.output.fileDescriptor)
        var recognised: [RecognisedFrame] = []
        var written = 0
        while let picture = try next(of: stream, from: extract) {
            if written < times.count {
                let lines = try lines(of: picture, with: recognizer, at: times[written], options: options)
                recognised.append(RecognisedFrame(time: times[written], lines: order.sorted(lines)))
            }
            written += 1
        }
        try extract.finish()
        guard written == times.count else {
            throw RecognizeError.pictureCount(file: path, asked: times.count, written: written)
        }

        return RecognitionReport(size: medium.size, languages: options.languages, frames: recognised)
    }

    // The arguments after `extract` of the `frames extract` that writes the pictures of `options` of `medium` to its
    // standard output.
    func extractArguments(
        _ options: RecognizeOptions,
        medium: Medium
    ) -> [String] {
        let number = JSONWriter().number

        return [options.media, "-"]
            + (options.fps.map { ["--fps", number($0)] } ?? [])
            + (options.page.map { ["--page", "\($0)"] } ?? [])
            + frameTimes.extractOptions(options.selection, of: medium)
            + (options.colorSpace.map { ["--color-space", $0] } ?? [])
    }

    // MARK: - Private
    // The next picture of the stream, nil after the last. A stream that stops being one stops with frames' own
    // message where extract failed, which ends its stream early or within a picture.
    private func next(
        of stream: PictureStreamReader,
        from extract: FramesProcess
    ) throws -> StreamPicture? {
        do {
            return try stream.next()
        } catch {
            try extract.finish()
            throw error
        }
    }

    // A failure names the option that chose the frame, none for a still or the start, the media and the media time.
    private func lines(
        of picture: StreamPicture,
        with recognizer: VisionRecognizer,
        at time: Double,
        options: RecognizeOptions
    ) throws -> [RecognisedLine] {
        do {
            guard let image = picture.image(), let read = pictureReader.picture(of: image) else {
                throw RecognitionFailure.unreadablePicture
            }

            return try recognizer.lines(in: read, scale: picture.scale)
        } catch {
            let option: String? = switch options.selection {
            case .start:
                nil

            case .at:
                "--at"

            case .range:
                "--from"
            }

            throw RecognizeError.recognitionFailed(option: option, file: options.media, time: time, message: "\(error)")
        }
    }
}
