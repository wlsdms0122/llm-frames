//
//  JSONMember.swift
//  ToolSupport
//
//  Created by JSilver on 11/15/26.
//

// A member of a JSON object, which keeps its members in the order written.
public struct JSONMember: Equatable, Sendable {
    // MARK: - Property
    public let key: String
    public let value: JSONValue

    // MARK: - Initializer
    public init(
        key: String,
        value: JSONValue
    ) {
        self.key = key
        self.value = value
    }

    // MARK: - Public
    // MARK: - Private
}
