//
//  FramesMediaReader.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import ToolSupport

// Reads a medium through frames (FRAMES-23): its frame times and size from `probe --frames --json`, and its pictures
// from the picture stream of `extract - --step frame`, so a quad lies in the media pixels of the frame frames shows at
// its time.
struct FramesMediaReader: MediaReader {
    // MARK: - Property
    private let runner: FramesRunner

    // MARK: - Initializer
    init(runner: FramesRunner) {
        self.runner = runner
    }

    // MARK: - Public
    func frames(of media: MediaArgument) throws -> MediumFrames {
        let probed = try runner.machineOutput("probe", [media.path] + media.rateOptions + ["--frames", "--json"])
        let kind = probed.objectValue?["kind"]?.stringValue
        switch kind {
        case "video", "imageSequence":
            break

        case "image", "page":
            throw TrackError.notVideo(file: media.path, kind: "a still")

        case "audio":
            throw TrackError.notVideo(file: media.path, kind: "sound")

        default:
            throw TrackError.framesOutput(command: "probe", reason: "no kind a medium has")
        }
        guard
            let size = probed.objectValue?["size"]?.arrayValue?.compactMap(\.numberValue),
            size.count == 2,
            let times = probed.objectValue?["frames"]?.arrayValue?.compactMap(\.numberValue),
            !times.isEmpty
        else {
            throw TrackError.framesOutput(command: "probe", reason: "no size or no frame times of a video")
        }
        let picture = Rectangle(x: 0, y: 0, width: size[0], height: size[1])
        switch media {
        case .file:
            guard let duration = probed.objectValue?["duration"]?.numberValue else {
                throw TrackError.framesOutput(command: "probe", reason: "no duration of a video")
            }

            return MediumFrames(frameTimes: times, picture: picture, duration: duration)

        case let .imageSequence(_, fps):
            return MediumFrames(frameTimes: times, picture: picture, duration: Double(times.count) / fps)
        }
    }

    func pictures(
        of media: MediaArgument,
        frameTimes: [Double],
        colorSpace: String?
    ) -> any PictureSource {
        ExtractedPictureSource(
            runner: runner,
            media: media,
            frameTimes: frameTimes,
            colorSpace: colorSpace
        )
    }

    // MARK: - Private
}
