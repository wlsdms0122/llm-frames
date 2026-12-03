//
//  RecognizeError.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

import ToolSupport

// A reason `ocr/recognize` cannot go on, which it prints as `ocr/recognize: <reason>`.
enum RecognizeError: Error, Equatable, CustomStringConvertible, Sendable {
    case unknownOption(option: String, allowed: [String])
    case missingValue(option: String, placeholder: String)
    case repeatedOption(option: String)
    case missingArgument(placeholder: String)
    case unexpectedArgument(argument: String)
    case relativePath(placeholder: String, path: String)
    case invalidValue(option: String, value: String, expected: String)
    case exclusiveOptions(option: String, other: String)
    case missingOption(option: String, placeholder: String)
    case imageSequenceWithoutRate(directory: String)
    case rateOfFile(file: String)
    case pageOfNonPDF(file: String, page: Int)
    case unnamedPage(file: String, pageCount: Int)
    case noPicture(file: String)
    case timeOnStill(file: String)
    case beforeMediaStart(option: String, time: Double, file: String)
    case atOrAfterMediaEnd(option: String, time: Double, file: String, end: Double)
    case afterMediaEnd(option: String, time: Double, file: String, end: Double)
    case nonPositiveStep(step: Double)
    case emptyRange(from: Double, to: Double)
    case unsupportedLanguage(tag: String, supported: [String])
    case framesNotGiven
    case unstartableFrames(path: String, reason: String)
    case framesFailed(command: String, reason: String)
    case unreadableOutput(command: String, reason: String)
    case unreadableStream(reason: String)
    case pictureCount(file: String, asked: Int, written: Int)
    // `option` is the option that chose the frame, nil where the frame is the one a still has or the start.
    case recognitionFailed(option: String?, file: String, time: Double, message: String)

    // MARK: - Property
    var description: String {
        switch self {
        case let .unknownOption(option, allowed):
            "unknown option \(quoted(option)). Allowed: \(allowed.joined(separator: ", "))"

        case let .missingValue(option, placeholder):
            "\(option) takes a value, \(placeholder)"

        case let .repeatedOption(option):
            "\(option) is given more than once"

        case let .missingArgument(placeholder):
            "missing \(placeholder)"

        case let .unexpectedArgument(argument):
            "unexpected argument \(quoted(argument))"

        case let .relativePath(placeholder, path):
            "\(placeholder) \(quoted(path)) is not an absolute path, and paths are absolute"

        case let .invalidValue(option, value, expected):
            "\(option) \(quoted(value)) is not \(expected)"

        case let .exclusiveOptions(option, other):
            "\(option) and \(other) are not given together"

        case let .missingOption(option, placeholder):
            "missing \(option) \(placeholder)"

        case let .imageSequenceWithoutRate(directory):
            "media \(quoted(directory)) is an image sequence, whose files give no rate, so --fps gives it, as its "
                + "media form's fps does"

        case let .rateOfFile(file):
            "--fps: media \(quoted(file)) is no image sequence directory, and a file gives its own rate"

        case let .pageOfNonPDF(file, page):
            "--page: media \(quoted(file)) is not a PDF, so it has no page \(page)"

        case let .unnamedPage(file, pageCount):
            "media \(quoted(file)) is a PDF of \(pageCount) pages, more than one picture, so --page names the page"

        case let .noPicture(file):
            "media \(quoted(file)) is sound, so it has no picture to read"

        case let .timeOnStill(file):
            "media \(quoted(file)) is a still, whose one picture is at time 0, so it takes neither --at nor a range"

        case let .beforeMediaStart(option, time, file):
            "\(option): media second \(number(time)) is before the start of \(quoted(file))"

        case let .atOrAfterMediaEnd(option, time, file, end):
            "\(option): media second \(number(time)) is at or after the end of \(quoted(file)) at \(number(end))"

        case let .afterMediaEnd(option, time, file, end):
            "\(option): media second \(number(time)) is after the end of \(quoted(file)) at \(number(end))"

        case let .nonPositiveStep(step):
            "--step: the step must be at least a microsecond, found \(number(step))"

        case let .emptyRange(from, to):
            "--from: \(number(from)) is not before --to \(number(to))"

        case let .unsupportedLanguage(tag, supported):
            "--languages: Vision cannot recognise the language \(tag). It recognises "
                + supported.joined(separator: ", ")

        case .framesNotGiven:
            "FRAMES_EXECUTABLE is not set: the tool is run by frames, as frames ocr/recognize"

        case let .unstartableFrames(path, reason):
            "frames at \(quoted(path)) cannot be run: \(reason)"

        case let .framesFailed(command, reason):
            "frames \(command): \(reason)"

        case let .unreadableOutput(command, reason):
            "frames \(command) --json printed no machine output this tool reads: \(reason)"

        case let .unreadableStream(reason):
            "frames extract - wrote no picture stream this tool reads: \(reason)"

        case let .pictureCount(file, asked, written):
            "frames extract wrote \(written) \(written == 1 ? "picture" : "pictures") of \(quoted(file)) for the "
                + "\(asked) \(asked == 1 ? "time" : "times") asked"

        case let .recognitionFailed(option, file, time, message):
            (option.map { "\($0): " } ?? "")
                + "Vision failed on \(quoted(file)) at media second \(number(time)): \(message)"
        }
    }

    // MARK: - Initializer
    // A frames command that gave the tool nothing it reads, in the tool's words.
    init(_ error: FramesError) {
        switch error {
        case let .unstartable(path, reason):
            self = .unstartableFrames(path: path, reason: reason)

        case let .failed(command, reason):
            self = .framesFailed(command: command, reason: reason)

        case let .unreadableOutput(command, reason):
            self = .unreadableOutput(command: command, reason: reason)

        case let .malformedStream(reason):
            self = .unreadableStream(reason: reason)

        case let .unreadableStream(reason):
            self = .unreadableStream(reason: "its standard output cannot be read: \(reason)")
        }
    }

    // MARK: - Public
    // MARK: - Private
    private func quoted(_ string: String) -> String {
        JSONWriter().string(string)
    }

    private func number(_ number: Double) -> String {
        JSONWriter().number(number)
    }
}
