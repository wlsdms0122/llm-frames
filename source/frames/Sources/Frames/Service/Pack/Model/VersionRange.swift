//
//  VersionRange.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// A range of versions, `^major[.minor[.patch]]`: the version written, with missing parts 0, up to the next major
// version.
package struct VersionRange: Equatable, Sendable {
    // MARK: - Property
    package let text: String
    let lowest: Version

    // MARK: - Initializer
    init?(_ text: String) {
        guard text.hasPrefix("^") else { return nil }

        let parts = text.dropFirst().split(separator: ".", omittingEmptySubsequences: false)
        guard let lowest = Version(parts: parts, count: 1...3) else { return nil }

        self.text = text
        self.lowest = lowest
    }

    // MARK: - Public
    func contains(_ version: Version) -> Bool {
        version.numbers[0] == lowest.numbers[0] && !version.numbers.lexicographicallyPrecedes(lowest.numbers)
    }

    // MARK: - Private
}
