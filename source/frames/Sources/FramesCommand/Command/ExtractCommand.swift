//
//  ExtractCommand.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

import Frames

// Writes the frames of a medium, an image sequence or a document over a range as PNG files in a directory, the one
// picture of a still or a page among them: one line for each file, or with `--json` the machine output that names each
// with the time of its frame and the scale of its pixels. With `-` for the directory it writes them to standard output
// as a stream of PAM images, each carrying its time and scale, and nothing else.
struct ExtractCommand: Command {
    // MARK: - Property
    let name = "extract"
    let synopsis = "<video | image sequence | image | pdf | document.json> <outdir | -> [--fps <rate>] [--page <n>] "
        + "[--from <t>] [--to <t>] [--step 1|frame] [--color-space <name>] [--json]"
    let summary = "Writes frames as full-size analysis pictures, PNG files named by their index, 0000.png, 0001.png "
        + "and on. A document gives its frames at sequence times as still draws them, a video or an image sequence "
        + "the frames shown at media times, or with --step frame every frame once, and an image or a page of a PDF "
        + "its one picture at time 0, a page drawn whole over white at the scale the machine output gives. With - "
        + "they go to standard output as a stream of PAM images, each with its frame's time and scale in its header."

    // MARK: - Initializer
    init() { }

    // MARK: - Lifecycle
    func run(
        _ options: ExtractOptions,
        in context: CommandContext
    ) throws {
        let source = try context.frameSource(
            FrameSourceArgument(options.source),
            fps: options.fps,
            page: options.page,
            command: name
        )
        switch options.output {
        case let .directory(directory):
            let report = try context.exporter.extract(
                source,
                range: options.range,
                colorSpace: options.colorSpace,
                to: directory
            )

            guard !options.isMachineOutput else {
                context.output.write(JSONWriter().write(report.machineOutput))
                return
            }
            for frame in report.frames {
                try context.reportWritten(frame.file)
            }

        case .stream:
            try context.exporter.extract(
                source,
                range: options.range,
                colorSpace: options.colorSpace,
                to: PictureStream(descriptor: context.output.streamDescriptor)
            )
        }
    }

    // MARK: - Public
    // MARK: - Private
}
