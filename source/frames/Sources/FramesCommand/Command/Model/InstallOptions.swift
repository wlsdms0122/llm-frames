//
//  InstallOptions.swift
//  FramesCommand
//
//  Created by JSilver on 11/30/26.
//

struct InstallOptions: CommandOptions, Equatable {
    // MARK: - Property
    static let rules: [OptionRule] = []
    static let positionals = [
        PositionalRule(
            "<directory>",
            help: "The pack's directory, as an absolute path. Its name is the pack's name."
        )
    ]

    let directory: String

    // MARK: - Initializer
    init(_ arguments: ScannedArguments) throws {
        self.directory = try arguments.requiredPositionalPath(at: 0)
    }

    // MARK: - Public
    // MARK: - Private
}
