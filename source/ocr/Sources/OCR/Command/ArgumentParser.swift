//
//  ArgumentParser.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

// Reads the command line of `ocr/recognize`. An option takes the argument after it as its value, `--json` and
// `--help` take none, and the one argument that is no option is the medium. frames' global options are taken wherever
// they stand, each with its value, and kept for the frames commands the tool runs.
struct ArgumentParser: Sendable {
    // MARK: - Property
    static let mediaPlaceholder = "<image | pdf | video | image sequence>"
    static let globalOptions = [
        "--theme": "<pack/name | /abs/theme.json>",
        "--decoder": "<name>",
        "--renderer": "<name>",
        "--mixer": "<name>",
        "--encoder": "<name>",
        "--shaper": "<name>",
        "--memory": "<size>"
    ]
    static let placeholders = [
        "--fps": "<rate>",
        "--page": "<n>",
        "--at": "<t>",
        "--from": "<t>",
        "--to": "<t>",
        "--step": "<s>",
        "--languages": "<tag>[,<tag>...]",
        "--color-space": "<name>"
    ]
    static let flags = ["--json", "--help"]
    static let ownOptions = ["--fps", "--page", "--at", "--from", "--to", "--step", "--languages", "--color-space"]
        + flags

    private static let rangeOptions = ["--from", "--to", "--step"]

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    func invocation(of arguments: [String]) throws -> Invocation {
        var values: [String: String] = [:]
        var flags: Set<String> = []
        var positionals: [String] = []
        var globalOptions: [String] = []
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            index += 1
            if Self.flags.contains(argument) {
                guard !flags.contains(argument) else { throw RecognizeError.repeatedOption(option: argument) }
                flags.insert(argument)
                continue
            }
            if let placeholder = Self.globalOptions[argument] ?? Self.placeholders[argument] {
                guard index < arguments.count else {
                    throw RecognizeError.missingValue(option: argument, placeholder: placeholder)
                }
                let value = arguments[index]
                index += 1
                if Self.globalOptions[argument] != nil {
                    globalOptions += [argument, value]
                    continue
                }
                guard values[argument] == nil else { throw RecognizeError.repeatedOption(option: argument) }
                values[argument] = value
                continue
            }
            if argument.hasPrefix("--") {
                throw RecognizeError.unknownOption(option: argument, allowed: Self.ownOptions)
            }
            positionals.append(argument)
        }
        if flags.contains("--help") {
            return .help
        }

        return .recognize(try options(
            positionals: positionals,
            values: values,
            isMachineOutput: flags.contains("--json"),
            globalOptions: globalOptions
        ))
    }

    // MARK: - Private
    private func options(
        positionals: [String],
        values: [String: String],
        isMachineOutput: Bool,
        globalOptions: [String]
    ) throws -> RecognizeOptions {
        guard let media = positionals.first else {
            throw RecognizeError.missingArgument(placeholder: Self.mediaPlaceholder)
        }
        if positionals.count > 1 {
            throw RecognizeError.unexpectedArgument(argument: positionals[1])
        }
        guard media.hasPrefix("/") else {
            throw RecognizeError.relativePath(placeholder: Self.mediaPlaceholder, path: media)
        }

        return RecognizeOptions(
            media: media,
            fps: try positiveNumber(of: "--fps", in: values),
            page: try page(in: values),
            selection: try selection(in: values),
            languages: try languages(in: values),
            colorSpace: values["--color-space"],
            isMachineOutput: isMachineOutput,
            globalOptions: globalOptions
        )
    }

    private func selection(in values: [String: String]) throws -> TimeSelection {
        let given = Self.rangeOptions.filter { values[$0] != nil }
        if let time = try time(of: "--at", in: values) {
            if let option = given.first {
                throw RecognizeError.exclusiveOptions(option: "--at", other: option)
            }

            return .at(time)
        }
        guard !given.isEmpty else { return .start }
        guard let step = try time(of: "--step", in: values) else {
            throw RecognizeError.missingOption(option: "--step", placeholder: "<s>")
        }

        return .range(FrameRange(
            from: try time(of: "--from", in: values),
            to: try time(of: "--to", in: values),
            step: step
        ))
    }

    private func time(
        of option: String,
        in values: [String: String]
    ) throws -> Double? {
        guard let value = values[option] else { return nil }
        guard let time = Double(value), time.isFinite else {
            throw RecognizeError.invalidValue(option: option, value: value, expected: "a number of seconds")
        }

        return time
    }

    private func positiveNumber(
        of option: String,
        in values: [String: String]
    ) throws -> Double? {
        guard let value = values[option] else { return nil }
        guard let number = Double(value), number.isFinite, number > 0 else {
            throw RecognizeError.invalidValue(option: option, value: value, expected: "a number above 0")
        }

        return number
    }

    private func page(in values: [String: String]) throws -> Int? {
        guard let value = values["--page"] else { return nil }
        guard let page = Int(value), page >= 1 else {
            throw RecognizeError.invalidValue(option: "--page", value: value, expected: "a whole number from 1")
        }

        return page
    }

    private func languages(in values: [String: String]) throws -> [LanguageTag]? {
        guard let value = values["--languages"] else { return nil }
        guard let languages = [LanguageTag](commaSeparated: value) else {
            throw RecognizeError.invalidValue(
                option: "--languages",
                value: value,
                expected: "BCP 47 tags separated by commas"
            )
        }

        return languages
    }
}
