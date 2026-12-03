//
//  Version+Later.swift
//  FramesTests
//
//  Created by JSilver on 12/2/26.
//

@testable import Frames

// The version of frames, and the versions after it that a document written by another frames can carry.
extension Version {
    // MARK: - Property
    static let current = Version(FramesVersion.current)!

    // `major.(minor + 1).0`.
    var laterMinor: String {
        "\(numbers[0]).\(numbers[1] + 1).0"
    }

    // `(major + 1).0.0`.
    var laterMajor: String {
        "\(numbers[0] + 1).0.0"
    }

    // The versions this one reads what they write, `major.0 up to major.minor`.
    var readRange: String {
        "\(numbers[0]).0 up to \(numbers[0]).\(numbers[1])"
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
