//
//  Version.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// A version, `major.minor.patch`: three whole numbers written in digits alone.
struct Version: Equatable, Sendable {
    // MARK: - Property
    let numbers: [Int]

    // MARK: - Initializer
    init?(_ text: String) {
        self.init(parts: text.split(separator: ".", omittingEmptySubsequences: false), count: 3...3)
    }

    // The version `parts` write, each in digits alone so a sign or a space does not pass for a number, where there
    // are as many as `count` takes, with the parts left out 0.
    init?(
        parts: [Substring],
        count: ClosedRange<Int>
    ) {
        let numbers = parts.compactMap { part in
            part.allSatisfy { $0.isASCII && $0.isNumber } ? Int(part) : nil
        }
        guard count.contains(parts.count), numbers.count == parts.count else { return nil }

        self.numbers = numbers + Array(repeating: 0, count: 3 - numbers.count)
    }

    // MARK: - Public
    // MARK: - Private
}
