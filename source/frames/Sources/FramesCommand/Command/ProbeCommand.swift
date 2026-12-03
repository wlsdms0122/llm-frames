//
//  ProbeCommand.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

import Frames

// Prints the facts of a media file, an image sequence directory or a page of a PDF through the decoder: the text for
// people, or with `--json` the machine output, which with `--frames` also gives the media time of every frame.
struct ProbeCommand: Command {
    // MARK: - Property
    let name = "probe"
    let synopsis = "<media> [--page <n>] [--frames] [--fps <rate>] [--json]"
    let summary = "Prints the kind, size, duration, frame rate, alpha, colour space, and audio channels and sample "
        + "rate of a medium, and the page count of a PDF. A fact the medium does not have is null. With --frames "
        + "the machine output also gives the media time of every frame in order: 0 alone for a still and a page, "
        + "and null for sound."

    // MARK: - Initializer
    init() { }

    // MARK: - Lifecycle
    func run(
        _ options: ProbeOptions,
        in context: CommandContext
    ) throws {
        let reporter = ProbeReporter(mediaFacts: context.roles.decoder)
        let text = switch options.output {
        case .text:
            try reporter.report(of: options.media, page: options.page).text + "\n"

        case .machine:
            JSONWriter().write(try reporter.report(of: options.media, page: options.page).machineOutput)

        case let .machineWithFrames(fps):
            JSONWriter().write(try reporter.framesReport(of: options.media, page: options.page, fps: fps).machineOutput)
        }

        context.output.write(text)
    }

    // MARK: - Public
    // MARK: - Private
}
