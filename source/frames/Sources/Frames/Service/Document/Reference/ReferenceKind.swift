//
//  ReferenceKind.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// A kind of thing a pack holds and a name finds (FRAMES-17 Packs), each in a folder of its pack.
package enum ReferenceKind: Equatable, Sendable, CaseIterable {
    case preset(PresetKind)
    case tool
    case theme
    case template
    case lut
    case media

    // MARK: - Property
    // Every kind, the presets first in the order of their kinds.
    package static var allCases: [ReferenceKind] {
        PresetKind.allCases.map(ReferenceKind.preset) + [.tool, .theme, .template, .lut, .media]
    }

    // The kind as a message names one, as `head preset`.
    var word: String {
        switch self {
        case let .preset(kind):
            "\(kind.rawValue) preset"

        case .tool:
            "tool"

        case .theme:
            "theme"

        case .template:
            "template"

        case .lut:
            "LUT"

        case .media:
            "media"
        }
    }

    // The kind as a message names more than one, as `head presets`.
    var plural: String {
        switch self {
        case .media:
            word

        default:
            "\(word)s"
        }
    }

    // One of the kind as a sentence names it, as `a head preset`.
    var singular: String {
        switch self {
        case .preset(.animation), .preset(.audio):
            "an \(word)"

        case .media:
            word

        default:
            "a \(word)"
        }
    }

    // How a document or a theme writes `name` as one of the kind.
    func form(of name: String) -> String {
        let quoted = JSONValue.string(name).written

        return switch self {
        case .preset(.transition):
            "\"transition\": \(quoted)"

        case .preset(.animation):
            "\"animation\": \(quoted)"

        case .preset(.filter):
            "\"filter\": \(quoted)"

        case .preset(.audio):
            "\"audioFilter\": \(quoted)"

        case .preset(.head):
            "\"start\": \(quoted) or \"end\": \(quoted)"

        case .tool:
            "{\"tool\": \(quoted), ...}"

        case .theme:
            "\"theme\": \(quoted)"

        case .template:
            "\"media\": {\"kind\": \"template\", \"template\": \(quoted)}"

        case .lut:
            "{\"kind\": \"lut\", \"file\": \(quoted)}"

        case .media:
            "\"media\": \(quoted)"
        }
    }

    // How a name of the kind is spelled.
    var rule: String {
        switch self {
        case .preset:
            "A preset is named <pack>/<name>, and the ones frames ships are frames/<name>"

        case .tool:
            "A tool is named <pack>/<name>"

        case .theme:
            "A theme is named <pack>/<name> or by an absolute path"

        case .template:
            "A template is named <pack>/<name> or by an absolute path"

        case .lut:
            "A LUT is named <pack>/<name> or by an absolute path"

        case .media:
            "Media is named <pack>/<name.ext>, <pack>/<dir> or by an absolute path"
        }
    }

    // Whether a name of the kind may be an absolute path, which names a file outside every pack.
    var takesPath: Bool {
        self != .tool
    }

    // The folder of a pack that holds the kind.
    var folder: String {
        switch self {
        case let .preset(kind):
            "presets/\(kind.rawValue)"

        case .tool:
            "tools"

        case .theme:
            "themes"

        case .template:
            "templates"

        case .lut:
            "luts"

        case .media:
            "media"
        }
    }

    // The extension a file of the kind takes, which its name leaves out, nil where the name is the entry's whole name.
    var pathExtension: String? {
        switch self {
        case .preset, .theme, .template:
            "json"

        case .lut:
            "cube"

        case .tool, .media:
            nil
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
