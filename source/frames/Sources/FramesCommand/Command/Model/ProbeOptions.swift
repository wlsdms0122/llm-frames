//
//  ProbeOptions.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

struct ProbeOptions: CommandOptions, Equatable {
    // MARK: - Property
    static let rules = [
        OptionRule.page,
        OptionRule(
            "--frames",
            help: "Also gives the media time of every frame, in order, in the machine output. It goes with --json."
        ),
        OptionRule(
            "--fps",
            value: "<rate>",
            help: "The rate of an image sequence, named by its directory, as its media form's fps, above 0, for the "
                + "times of its frames. --frames on an image sequence needs it, and nothing else takes it."
        ),
        OptionRule.json
    ]
    static let positionals = [
        PositionalRule(
            "<media>",
            help: "An image, video, audio or PDF file, or a directory of frames as an image sequence, as an absolute "
                + "path."
        )
    ]

    let media: String
    let page: Int?
    let output: ProbeOutput

    // MARK: - Initializer
    init(_ arguments: ScannedArguments) throws {
        self.media = try arguments.requiredPositionalPath(at: 0)
        self.page = try arguments.page(of: "--page")
        self.output = try Self.output(of: arguments)
    }

    // MARK: - Public
    // MARK: - Private
    // `--frames` goes with `--json`, since the list is for programs, and `--fps` with `--frames`, since it gives only
    // the times of an image sequence's frames.
    private static func output(of arguments: ScannedArguments) throws -> ProbeOutput {
        let fps = try arguments.positiveNumber(of: "--fps")
        guard arguments.isSet("--frames") else {
            guard fps == nil else {
                throw CommandError.rateWithoutFrames(command: arguments.command)
            }

            return arguments.isSet("--json") ? .machine : .text
        }
        guard arguments.isSet("--json") else {
            throw CommandError.framesWithoutMachineOutput(command: arguments.command)
        }

        return .machineWithFrames(fps: fps)
    }
}
