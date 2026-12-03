//
//  ExtractOptions.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

import Frames

struct ExtractOptions: CommandOptions, Equatable {
    // MARK: - Property
    static let rules = [
        OptionRule.fps,
        OptionRule.page,
        OptionRule.from,
        OptionRule.to,
        OptionRule(
            "--step",
            value: "<s> | frame",
            help: "The seconds between frames, at least a microsecond, each the frame shown at its time, or frame for "
                + "every frame whose own time lies in the range, once. A still and a page take none. Default: 1."
        ),
        OptionRule(
            "--color-space",
            value: "<name>",
            help: "The colour space a medium is read in, over what the file says, as a media clip's colorSpace, one "
                + "of standard dynamic range for a page. A document takes none. Default: the file's tags."
        ),
        OptionRule.json
    ]
    static let positionals = [
        PositionalRule(
            "<video | image sequence | image | pdf | document.json>",
            help: "A medium with a picture as an absolute path, an image sequence as the absolute path of its "
                + "directory, or a document: a .json file, a pack template <pack>/<name>, or - for standard input."
        ),
        PositionalRule(
            "<outdir | ->",
            help: "The directory the PNG files go in, as an absolute path, made when it is missing, or - for a "
                + "stream of PAM images on standard output, each with its frame's time and scale in its header."
        )
    ]

    let source: String
    let fps: Double?
    let page: Int?
    let output: ExtractOutput
    let range: ExtractRange
    let colorSpace: ColorSpace?
    let isMachineOutput: Bool

    // MARK: - Initializer
    init(_ arguments: ScannedArguments) throws {
        self.source = try arguments.requiredPositional(at: 0)
        self.fps = try arguments.positiveNumber(of: "--fps")
        self.page = try arguments.page(of: "--page")
        self.output = try arguments.requiredPositional(at: 1) == "-" ? .stream : .directory(
            try arguments.requiredPositionalPath(at: 1)
        )
        self.range = ExtractRange(
            from: try arguments.time(of: "--from"),
            to: try arguments.time(of: "--to"),
            step: try Self.step(of: arguments)
        )
        self.colorSpace = try arguments.choice(of: "--color-space")
        self.isMachineOutput = arguments.isSet("--json")
        guard output != .stream || !isMachineOutput else {
            throw CommandError.machineOutputOfStream(command: arguments.command)
        }
    }

    // MARK: - Public
    // MARK: - Private
    // A number of seconds, or the word `frame`.
    private static func step(of arguments: ScannedArguments) throws -> ExtractStep? {
        guard let value = arguments.value(of: "--step") else { return nil }
        guard value != "frame" else { return .frame }
        guard let seconds = Double(value), seconds.isFinite else {
            throw CommandError.invalidValue(
                command: arguments.command,
                option: "--step",
                value: value,
                expected: "a number of seconds or frame"
            )
        }

        return .seconds(seconds)
    }
}
