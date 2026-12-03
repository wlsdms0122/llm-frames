//
//  ProviderError.swift
//  Frames
//
//  Created by JSilver on 11/19/26.
//

// `place` is where the document asked the shaping provider, and `kind` the kind of value there.
enum ProviderError: Error, Equatable, CustomStringConvertible, Sendable {
    case shapingFailed(
        place: Place,
        kind: String,
        message: String
    )

    // MARK: - Property
    var description: String {
        switch self {
        case let .shapingFailed(place, kind, message):
            "\(place) (\(kind)): the shaping provider failed: \(message)"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
