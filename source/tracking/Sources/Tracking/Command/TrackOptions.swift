//
//  TrackOptions.swift
//  Tracking
//
//  Created by JSilver on 11/17/26.
//

// The tool's command line. frames runs a tool with the global options written before its name and then the arguments
// after it (FRAMES-25 Tools), so the arguments begin with those of frames' global options that apply to the commands
// the tool runs, each with a value, which it gives every frames command it runs. The rest are the tool's own: the
// medium and each option with a value, in any order.
struct TrackOptions: Equatable, Sendable {
    // MARK: - Property
    static let defaultMinimumConfidence = 0.91
    static let globalOptions = ["--theme", "--decoder", "--renderer", "--mixer", "--encoder", "--shaper", "--memory"]
    static let rules = [
        OptionRule(
            "--fps",
            value: "<rate>",
            help: "The rate of an image sequence, named by its directory, as its media form's fps, above 0. An image "
                + "sequence needs it, and nothing else takes it."
        ),
        OptionRule("--at", value: "<t>", help: "The media time of the frame the target is on."),
        OptionRule(
            "--area",
            value: "<area>",
            help: "The target as an area, JSON text [x, y, w, h] in the frame at --at. It or --quad is given."
        ),
        OptionRule(
            "--quad",
            value: "<quad>",
            help: "The target as a quadrilateral, JSON text [[x, y], [x, y], [x, y], [x, y]] in the frame at --at: "
                + "its top left, top right, bottom right and bottom left corners, a corner pin's order. It is "
                + "strictly convex, and the planar tracker tracks it in perspective. It or --area is given."
        ),
        OptionRule(
            "--to",
            value: "<t>",
            help: "Tracks only the frames shown between --at and --to, which may lie on either side. "
                + "Default: the whole medium."
        ),
        OptionRule(
            "--color-space",
            value: "<name>",
            help: "The colour space the media are read in, over what the file says, as a media clip's colorSpace, "
                + "a name frames extract takes. Default: the file's tags."
        ),
        OptionRule(
            "--tracker",
            value: "point|planar",
            help: "The tracker: point tracks by similarity images of the target, planar by its image under the "
                + "homography of the plane it lies on, in perspective. Default: point."
        ),
        OptionRule(
            "--min-confidence",
            value: "<c>",
            help: "The least confidence, from 0 to 1, a frame tracked is taken to bear out the target's place with. "
                + "Default: \(TrackOptions.defaultMinimumConfidence)."
        ),
        OptionRule(
            "--below-confidence",
            value: "continue|stop",
            help: "What a frame tracked below --min-confidence does: continue keeps it and goes on, and the runs of "
                + "such frames are named on standard error, and stop loses the target there. Default: continue."
        ),
        OptionRule(
            "--print",
            value: "motion|report",
            help: "What is printed: motion, the motion data a clip's motion takes, or report, {motion, confidence, "
                + "lowConfidence}, that motion data, each sample's confidence and the runs of frames tracked below "
                + "--min-confidence, each [first, last]. Default: motion."
        )
    ]

    let globalArguments: [String]
    let media: String
    let fps: Double?
    let time: Double
    let target: TrackTarget
    let end: Double?
    let colorSpace: String?
    let tracker: TrackerName
    let minimumConfidence: Double
    let belowConfidence: BelowConfidenceAction
    let printed: PrintedForm

    // MARK: - Initializer
    init(_ arguments: [String]) throws {
        var index = arguments.startIndex
        while index < arguments.endIndex, Self.globalOptions.contains(arguments[index]) {
            guard index + 1 < arguments.endIndex else {
                throw TrackError.missingValue(option: arguments[index], placeholder: "as frames takes it")
            }
            index += 2
        }
        self.globalArguments = Array(arguments[..<index])

        var values: [String: String] = [:]
        var positionals: [String] = []
        while index < arguments.endIndex {
            let argument = arguments[index]
            guard argument.hasPrefix("--") else {
                positionals.append(argument)
                index += 1
                continue
            }
            guard let rule = Self.rules.first(where: { $0.name == argument }) else {
                throw TrackError.unknownOption(option: argument, allowed: Self.rules.map(\.name))
            }
            guard values[argument] == nil else { throw TrackError.repeatedOption(option: argument) }
            guard index + 1 < arguments.endIndex else {
                throw TrackError.missingValue(option: argument, placeholder: rule.value)
            }
            values[argument] = arguments[index + 1]
            index += 2
        }

        guard let media = positionals.first else { throw TrackError.missingMedia }
        guard positionals.count == 1 else { throw TrackError.unexpectedArgument(argument: positionals[1]) }
        guard media.hasPrefix("/") else { throw TrackError.relativePath(path: media) }
        guard let time = try Self.time(values["--at"], option: "--at") else {
            throw TrackError.missingOption(option: "--at <t>")
        }

        self.media = media
        self.fps = try values["--fps"].map { text in
            guard let fps = Double(text), fps.isFinite, fps > 0 else {
                throw TrackError.invalidValue(option: "--fps", value: text, expected: "a number above 0")
            }

            return fps
        }
        self.time = time
        self.target = try Self.target(area: values["--area"], quad: values["--quad"])
        self.end = try Self.time(values["--to"], option: "--to")
        self.colorSpace = values["--color-space"]
        self.tracker = try values["--tracker"].map { text in
            guard let tracker = TrackerName(rawValue: text) else {
                throw TrackError.invalidValue(
                    option: "--tracker",
                    value: text,
                    expected: "one of " + TrackerName.allCases.map(\.rawValue).joined(separator: ", ")
                )
            }

            return tracker
        } ?? .point
        self.minimumConfidence = try values["--min-confidence"].map { text in
            guard let confidence = Double(text), (0...1).contains(confidence) else {
                throw TrackError.invalidValue(option: "--min-confidence", value: text, expected: "a number from 0 to 1")
            }

            return confidence
        } ?? Self.defaultMinimumConfidence
        self.belowConfidence = try values["--below-confidence"].map { text in
            guard let action = BelowConfidenceAction(rawValue: text) else {
                throw TrackError.invalidValue(
                    option: "--below-confidence",
                    value: text,
                    expected: "one of " + BelowConfidenceAction.allCases.map(\.rawValue).joined(separator: ", ")
                )
            }

            return action
        } ?? .continue
        self.printed = try values["--print"].map { text in
            guard let printed = PrintedForm(rawValue: text) else {
                throw TrackError.invalidValue(
                    option: "--print",
                    value: text,
                    expected: "one of " + PrintedForm.allCases.map(\.rawValue).joined(separator: ", ")
                )
            }

            return printed
        } ?? .motion
    }

    // MARK: - Public
    // MARK: - Private
    // A media time in seconds, nil where the option is not given.
    private static func time(
        _ text: String?,
        option: String
    ) throws -> Double? {
        guard let text else { return nil }
        guard let time = Double(text), time.isFinite else {
            throw TrackError.invalidValue(option: option, value: text, expected: "a number of seconds")
        }

        return time
    }

    // The target, from exactly one of `--area` and `--quad`.
    private static func target(
        area: String?,
        quad: String?
    ) throws -> TrackTarget {
        switch (area, quad) {
        case let (area?, nil):
            return .area(area)

        case let (nil, quad?):
            return .quad(quad)

        case (.some, .some):
            throw TrackError.exclusiveOptions(option: "--area", other: "--quad")

        case (nil, nil):
            throw TrackError.missingEitherOption(option: "--area <area>", other: "--quad <quad>")
        }
    }
}
