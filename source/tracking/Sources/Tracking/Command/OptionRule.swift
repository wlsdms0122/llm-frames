//
//  OptionRule.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

// An option the tool takes, with the value it is written with and what it means, for the usage text.
struct OptionRule: Equatable, Sendable {
    // MARK: - Property
    let name: String
    let value: String
    let help: String

    // MARK: - Initializer
    init(
        _ name: String,
        value: String,
        help: String
    ) {
        self.name = name
        self.value = value
        self.help = help
    }

    // MARK: - Public
    // MARK: - Private
}
