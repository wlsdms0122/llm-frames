//
//  RecognizeTool.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import ToolSupport

// The tool `ocr/recognize`: reads its command line, recognises the medium through the frames in `FRAMES_EXECUTABLE`,
// and prints the text for people, or with `--json` the machine output. A reason it cannot go on goes to standard
// error as `ocr/recognize: <reason>` with exit code 1. It reads the pictures from frames' picture stream.
public struct RecognizeTool: Sendable {
    // MARK: - Property
    static let name = "ocr/recognize"
    static let usage = """
        frames ocr/recognize <image | pdf | video | image sequence> [--fps <rate>] [--page <n>] \
        [--at <t> | --from <t> --to <t> --step <s>] [--languages <tag>[,<tag>...]] [--color-space <name>] [--json]

        Prints the picture's size, then each recognised line as [x, y, w, h] and its text in media pixels, for a page \
        of a PDF in points, top to bottom by row and left to right within a row. Over a range it does this for each \
        frame, under its media time.

          <image | pdf | video | image sequence>  An image or a PDF, read whole, or a video or an image sequence's \
        directory, read at --at or over a range, as an absolute path.
          --fps <rate>                            The rate of an image sequence, named by its directory, as its media \
        form's fps, above 0. An image sequence needs it, and nothing else takes it.
          --page <n>                              The page of a PDF, from 1. Default: the one page of a PDF of one \
        page.
          --at <t>                                The media time a video or an image sequence is read at, in \
        [0, duration). Default: 0.
          --from <t>                              The time of the first frame of a range. Default: 0.
          --to <t>                                The time the frames of a range stop before, at most the end. \
        Default: the end.
          --step <s>                              The seconds between the frames of a range, at least a microsecond. \
        A range needs it.
          --languages <tag>[,<tag>...]            The recognition languages, BCP 47 tags in order of preference. \
        Default: Vision detects the language of each picture.
          --color-space <name>                    The colour space the medium is read in, over what the file says, \
        as a media clip's colorSpace, as frames extract takes it. Default: the file's tags.
          --json                                  Prints the machine output, one JSON object.
          --help                                  Prints this help.

        The global options of frames given before ocr/recognize are passed to every frames command it runs, probe and \
        extract. The frames it runs is the one that runs it, whose executable frames gives in FRAMES_EXECUTABLE.
        """

    // MARK: - Initializer
    public init() { }

    // MARK: - Public
    // The exit code.
    public func run(
        arguments: [String],
        environment: [String: String]
    ) -> Int32 {
        do {
            switch try ArgumentParser().invocation(of: arguments) {
            case .help:
                write(Self.usage + "\n", to: .standardOutput)

            case let .recognize(options):
                let report = try report(of: options, executable: environment[FramesRunner.executableVariable])
                write(
                    options.isMachineOutput ? JSONWriter().write(report.machineOutput) : report.text + "\n",
                    to: .standardOutput
                )
            }

            return 0
        } catch {
            let reason = (error as? FramesError).map { RecognizeError($0) as any Error } ?? error
            write("\(Self.name): \(reason)\n", to: .standardError)
            return 1
        }
    }

    // MARK: - Private
    private func report(
        of options: RecognizeOptions,
        executable: String?
    ) throws -> RecognitionReport {
        guard let executable, !executable.isEmpty else { throw RecognizeError.framesNotGiven }

        let frames = FramesRunner(executable: executable, globalOptions: options.globalOptions)

        return try Recognizer(frames: frames).report(of: options)
    }

    private func write(
        _ text: String,
        to handle: FileHandle
    ) {
        handle.write(Data(text.utf8))
    }
}
