//
//  TrackError.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

import ToolSupport

// The reasons the tool cannot go on, each printed after `tracking/track: ` on standard error.
enum TrackError: Error, Equatable, CustomStringConvertible, Sendable {
    case missingMedia
    case unexpectedArgument(argument: String)
    case relativePath(path: String)
    case unknownOption(option: String, allowed: [String])
    case missingValue(option: String, placeholder: String)
    case repeatedOption(option: String)
    case missingOption(option: String)
    case missingEitherOption(option: String, other: String)
    case exclusiveOptions(option: String, other: String)
    case invalidValue(option: String, value: String, expected: String)
    case framesUnset
    case framesNotRun(path: String, reason: String)
    case framesStopped(command: String, message: String)
    case framesOutput(command: String, reason: String)
    case unreadablePicture(time: Double)
    case absentMedia(file: String)
    case rateOfFile(file: String)
    case imageSequenceWithoutRate(directory: String)
    case notVideo(file: String, kind: String)
    case areaForm(place: String, found: JSONValue)
    case areaNumber(place: String, found: JSONValue, isSize: Bool)
    case areaSize(place: String, size: Double)
    case quadForm
    case quadNotConvex
    case beforeMediaStart(option: String, time: Double, file: String)
    case atOrAfterMediaEnd(option: String, time: Double, file: String, end: Double)
    case afterMediaEnd(option: String, time: Double, file: String, end: Double)
    case targetNotTracked(option: String, time: Double, file: String)

    // MARK: - Property
    var description: String {
        switch self {
        case .missingMedia:
            "missing <video | image sequence>"

        case let .unexpectedArgument(argument):
            "unexpected argument \(quoted(argument))"

        case let .relativePath(path):
            "<video | image sequence> \(quoted(path)) is not an absolute path, and paths are absolute"

        case let .unknownOption(option, allowed):
            "unknown option \(quoted(option)). Allowed: \(allowed.joined(separator: ", "))"

        case let .missingValue(option, placeholder):
            "\(option) takes a value, \(placeholder)"

        case let .repeatedOption(option):
            "\(option) is given more than once"

        case let .missingOption(option):
            "missing \(option)"

        case let .missingEitherOption(option, other):
            "missing \(option) or \(other)"

        case let .exclusiveOptions(option, other):
            "\(option) and \(other) are not given together"

        case let .invalidValue(option, value, expected):
            "\(option) \(quoted(value)) is not \(expected)"

        case .framesUnset:
            "FRAMES_EXECUTABLE is not set, and it names the frames the tool reads media through: run the tool as "
                + "frames tracking/track, or set it to the path of a frames executable"

        case let .framesNotRun(path, reason):
            "FRAMES_EXECUTABLE \(quoted(path)) cannot be run: \(reason)"

        case let .framesStopped(command, message):
            "frames \(command) stopped: \(message)"

        case let .framesOutput(command, reason):
            "frames \(command) printed what the tool does not read: \(reason)"

        case let .unreadablePicture(time):
            "the picture of media second \(number(time)) frames extract wrote is no RGB image the tool reads"

        case let .absentMedia(file):
            "media \(quoted(file)) is not there"

        case let .rateOfFile(file):
            "--fps: media \(quoted(file)) is no image sequence directory, and a file gives its own rate"

        case let .imageSequenceWithoutRate(directory):
            "media \(quoted(directory)) is an image sequence, whose files give no rate, so --fps gives it, as its "
                + "media form's fps does"

        case let .notVideo(file, kind):
            "media \(quoted(file)) is \(kind), and only a video or an image sequence has frames to track"

        case let .areaForm(place, found):
            "\(place): a rect area is four numbers [x, y, w, h], found \(JSONWriter().line(found))"

        case let .areaNumber(place, found, isSize):
            "\(place): expected a number\(isSize ? " above 0" : ""), found \(JSONWriter().line(found))"

        case let .areaSize(place, size):
            "\(place): \(number(size)) is not above 0"

        case .quadForm:
            "--quad: a quadrilateral is four points [x, y] of numbers, its top left, top right, bottom right and bottom "
                + "left corners"

        case .quadNotConvex:
            "--quad: the quadrilateral is not strictly convex, so it is no plane to track"

        case let .beforeMediaStart(option, time, file):
            "\(option): media second \(number(time)) is before the start of \(quoted(file))"

        case let .atOrAfterMediaEnd(option, time, file, end):
            "\(option): media second \(number(time)) is at or after the end of \(quoted(file)) at \(number(end))"

        case let .afterMediaEnd(option, time, file, end):
            "\(option): media second \(number(time)) is after the end of \(quoted(file)) at \(number(end))"

        case let .targetNotTracked(option, time, file):
            "\(option): the tracker tracks the target on no frame of \(quoted(file)) from media second "
                + "\(number(time)), since none of it lies inside the picture or the tracker loses it there"
        }
    }

    // MARK: - Initializer
    // A frames command that gave the tool nothing it reads, in the tool's words.
    init(_ error: FramesError) {
        switch error {
        case let .unstartable(path, reason):
            self = .framesNotRun(path: path, reason: reason)

        case let .failed(command, reason):
            self = .framesStopped(command: command, message: reason)

        case let .unreadableOutput(command, reason):
            self = .framesOutput(command: command, reason: reason)

        case let .malformedStream(reason):
            self = .framesOutput(command: "extract", reason: reason)

        case let .unreadableStream(reason):
            self = .framesOutput(command: "extract", reason: "its picture stream cannot be read: \(reason)")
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
