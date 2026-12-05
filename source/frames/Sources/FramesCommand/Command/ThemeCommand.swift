//
//  ThemeCommand.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

import Frames

// Prints the theme in effect: the base theme, which is also the list of every key a theme can hold, or the theme a
// document's sequence resolves with, or with `--faces` the faces of the pack fonts its `font` list is set in.
struct ThemeCommand: Command {
    // MARK: - Property
    let name = "theme"
    let synopsis = "[<document.json>] [--nested <place>] [--args <args.json>] [--faces]"
    let summary = "Prints the theme in effect: without a document the base theme, which is also the list of every "
        + "group a theme holds, and with one the theme its sequence resolves with, its theme over --theme over the "
        + "base theme, or a template's theme over the base theme with --args applied. With --nested it prints the "
        + "theme of the sequence nested at a place, merged over the one in effect where it is written. With --faces "
        + "it prints instead, as JSON, the faces of the theme's font families that the pack its font list is written "
        + "in carries. A resolved document keeps no theme, so it stops."

    // MARK: - Initializer
    init() { }

    // MARK: - Lifecycle
    func run(
        _ options: ThemeOptions,
        in context: CommandContext
    ) throws {
        guard let document = options.document else {
            guard options.printsFaces else {
                context.output.write(BaseTheme.text + "\n")
                return
            }

            context.output.write(JSONWriter().write(try ThemeReporter(planner: context.planner(in: nil)).baseFaces()))
            return
        }

        switch try context.document(document, arguments: options.arguments, command: name) {
        case let .document(document, pack, theme, arguments):
            let reporter = ThemeReporter(planner: context.planner(in: pack))
            let value = try options.printsFaces
                ? reporter.faces(of: document, theme: theme, arguments: arguments, nested: options.nested)
                : reporter.theme(of: document, theme: theme, arguments: arguments, nested: options.nested)
            context.output.write(JSONWriter().write(value))

        case .resolved:
            throw CommandError.themeOfResolvedDocument
        }
    }

    // MARK: - Public
    // MARK: - Private
}
