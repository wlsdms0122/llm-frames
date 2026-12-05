//
//  CommandError.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

import Frames

// Why a command line stops before or around what the library does. A message about a command's arguments names the
// command, and one about the global options or the command line as a whole names the option.
enum CommandError: Error, Equatable, CustomStringConvertible, Sendable {
    case unknownOption(command: String?, option: String, allowed: [String])
    case missingValue(command: String?, option: String, placeholder: String)
    case repeatedOption(command: String?, option: String)
    case missingOption(command: String, option: String, placeholder: String?)
    case missingArgument(command: String, placeholder: String)
    case unexpectedArgument(command: String, argument: String)
    case relativePath(command: String, option: String, path: String)
    case invalidValue(command: String?, option: String, value: String, expected: String)
    case framesWithoutMachineOutput(command: String)
    case rateWithoutFrames(command: String)
    case pageOfDocument(command: String)
    case pageOfImageSequence(command: String, directory: String, page: Int)
    case argumentsAfterVersion(arguments: [String])
    case argumentsAfterHelp(arguments: [String])
    case unknownRole(option: String, role: String, name: String, known: [String])
    case unknownCommand(name: String)
    case unknownTool(UnknownReference)
    case unstartableTool(path: String, reason: String)
    case unknownDocument(command: String, argument: String)
    case unknownReference(command: String, reference: UnknownReference)
    case missingFile(path: String)
    case unwritableFile(path: String)
    case resolvedExtension(path: String)
    case reportExtension(path: String)
    case reportOverOutput(path: String)
    case unknownPresetKind(kind: String, known: [String])
    case unknownPack(UnknownPack)
    case missingLabelFace(name: String, file: String)
    case argumentsOfMedium(command: String, path: String)
    case rateOfDocument(command: String)
    case machineOutputOfStream(command: String)
    case themeOfResolvedDocument
    // A document whose first character other than white space is not `{`, with where reading it as JSON stopped.
    case notDocument(JSONError)
    // Standard input given for a document that holds nothing or white space alone.
    case emptyStandardInput

    // MARK: - Property
    var description: String {
        switch self {
        case let .unknownOption(command, option, allowed):
            allowed.isEmpty
                ? "\(prefix(command))unknown option \(quoted(option)). It takes no options"
                : "\(prefix(command))unknown option \(quoted(option)). Allowed: \(allowed.joined(separator: ", "))"
                    + suggestion(forOption: option, among: allowed)

        case let .missingValue(command, option, placeholder):
            "\(prefix(command))\(option) takes a value, \(placeholder)"

        case let .repeatedOption(command, option):
            "\(prefix(command))\(option) is given more than once"

        case let .missingOption(command, option, placeholder):
            "\(command): missing \([option, placeholder].compactMap(\.self).joined(separator: " "))"

        case let .missingArgument(command, placeholder):
            "\(command): missing \(placeholder)"

        case let .unexpectedArgument(command, argument):
            "\(command): unexpected argument \(quoted(argument))"

        case let .relativePath(command, option, path):
            "\(command): \(option) \(quoted(path)) is not an absolute path, and paths are absolute"

        case let .invalidValue(command, option, value, expected):
            "\(prefix(command))\(option) \(quoted(value)) is not \(expected)"

        case let .framesWithoutMachineOutput(command):
            "\(command): --frames goes with --json, since the list of frame times is for programs"

        case let .rateWithoutFrames(command):
            "\(command): --fps goes with --frames, since it gives only the times of an image sequence's frames, and "
                + "\(command) reports what the files hold"

        case let .pageOfDocument(command):
            "\(command): --page names a page of a PDF, and a document is no PDF"

        case let .pageOfImageSequence(command, directory, page):
            "\(command): --page: media \(quoted(directory)) is an image sequence, not a PDF, so it has no page \(page)"

        case let .argumentsAfterVersion(arguments):
            "--version takes no arguments, found \(arguments.map(quoted).joined(separator: ", "))"

        case let .argumentsAfterHelp(arguments):
            "--help takes no arguments, found \(arguments.map(quoted).joined(separator: ", ")). "
                + "A command's help is frames <command> --help"

        case let .unknownRole(option, role, name, known):
            "\(option): unknown \(role) \(quoted(name)). Known: \(known.joined(separator: ", "))"
                + NameHint.suggestion(for: name, among: known)

        case let .unknownCommand(name):
            "unknown command \(quoted(name))"

        case let .unknownTool(tool):
            "\(tool)"

        case let .unstartableTool(path, reason):
            "\(path): the tool cannot be started: \(reason)"

        case let .unknownDocument(command, argument):
            "\(command): the document \(quoted(argument)) is not an absolute path, <pack>/<name> or -, "
                + "and paths are absolute"

        case let .unknownReference(command, reference):
            "\(command): \(reference)"

        case let .missingFile(path):
            "\(path): the file is not there"

        case let .unwritableFile(path):
            "\(path): the file cannot be written"

        case let .resolvedExtension(path):
            "resolve: \(quoted(path)): a resolved document is written to a .json file"

        case let .reportExtension(path):
            "render: --report \(quoted(path)): a run's report is written to a .json file"

        case let .reportOverOutput(path):
            "render: --report \(quoted(path)): the report would be written over a file the render writes"

        case let .unknownPresetKind(kind, known):
            "presets: unknown kind \(quoted(kind)). Known: \(known.joined(separator: ", "))"
                + NameHint.suggestion(for: kind, among: known)

        case let .unknownPack(pack):
            "packs: \(pack)"

        case let .missingLabelFace(name, file):
            "\(quoted(file)): the file has no face \(quoted(name)), which time labels are set in"

        case let .argumentsOfMedium(command, path):
            "\(command): media \(quoted(path)) has no params, so it takes no --args"

        case let .rateOfDocument(command):
            "\(command): --fps gives an image sequence its rate, and a document's frames are at sequence times"

        case let .machineOutputOfStream(command):
            "\(command): --json names the files of a directory, and with - standard output holds the stream, whose "
                + "pictures carry their own time and scale"

        case .themeOfResolvedDocument:
            "theme: a resolved document keeps no theme, since resolve wrote what its theme gives into its clips"

        case let .notDocument(error):
            "\(error), so this is not a frames document, which is a JSON object"

        case .emptyStandardInput:
            "standard input is empty, so there is no document to read"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
    private func prefix(_ command: String?) -> String {
        command.map { "\($0): " } ?? ""
    }

    // The hint an unknown option's message ends with, the option of `allowed` nearest `option` by what each writes
    // after its dashes, which every option begins with, or nothing where none is near.
    private func suggestion(
        forOption option: String,
        among allowed: [String]
    ) -> String {
        let name = { (option: String) in String(option.drop { $0 == "-" }) }
        let options = allowed.sorted()
        guard
            let nearest = NameHint.nearest(to: name(option), among: options.map(name)),
            let near = options.first(where: { name($0) == nearest })
        else { return "" }

        return ". Did you mean \(quoted(near))?"
    }

    private func quoted(_ string: String) -> String {
        JSONValue.string(string).written
    }
}
