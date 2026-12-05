//
//  ThemeOptions.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

// `--nested` and `--args` are read with a document, so either without one stops, asking for it.
struct ThemeOptions: CommandOptions, Equatable {
    // MARK: - Property
    static let rules = [
        OptionRule(
            "--nested",
            value: "<place>",
            help: "The place of a compound clip or template instance, as timeline prints it, whose nested sequence's "
                + "theme is printed instead. Default: none."
        ),
        OptionRule.arguments,
        OptionRule(
            "--faces",
            help: "Prints instead the faces of the pack fonts the theme's font list is set in, as JSON: each face's "
                + "family, PostScript name, file, weight, width and style. A family the pack does not carry, and a "
                + "list written in no pack, give none."
        )
    ]
    static let positionals = [
        PositionalRule(
            "<document.json>",
            help: "A document or a template, whose theme is printed: an absolute path, a pack template <pack>/<name>, "
                + "or - for standard input. Default: none, for the base theme."
        )
    ]

    let document: String?
    let nested: String?
    let arguments: String?
    let printsFaces: Bool

    // MARK: - Initializer
    init(_ arguments: ScannedArguments) throws {
        self.nested = arguments.value(of: "--nested")
        self.arguments = try arguments.path(of: "--args")
        self.printsFaces = arguments.isSet("--faces")
        self.document = self.nested == nil && self.arguments == nil
            ? arguments.positional(at: 0)
            : try arguments.requiredPositional(at: 0)
    }

    // MARK: - Public
    // MARK: - Private
}
