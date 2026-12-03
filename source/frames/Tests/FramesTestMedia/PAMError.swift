//
//  PAMError.swift
//  FramesTestMedia
//
//  Created by JSilver on 11/28/26.
//

import Darwin

package enum PAMError: Error, Equatable, CustomStringConvertible, Sendable {
    case malformed(String)
    case unreadable(Int32)

    // MARK: - Property
    package var description: String {
        switch self {
        case let .malformed(reason):
            "not a PAM stream: \(reason)"

        case let .unreadable(code):
            "the PAM stream cannot be read: \(String(cString: strerror(code)))"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
