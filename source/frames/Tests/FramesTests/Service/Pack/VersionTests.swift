//
//  VersionTests.swift
//  FramesTests
//
//  Created by JSilver on 11/30/26.
//

import Testing

@testable import Frames

@Suite("Version Tests")
struct VersionTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a version is three whole numbers")
    func readsVersion() throws {
        // Given, When
        let sut = try #require(Version("1.20.3"))

        // Then
        #expect(sut.numbers == [1, 20, 3])
    }

    @Test(
        "only major.minor.patch in digits is a version",
        arguments: ["1.4", "1", "1.4.0.2", "1..4.0", "1.4.0.x", "1.2.0-beta.9", "v1.2.0", "1.2.+3", "1.2. 3", ""]
    )
    func refusesOtherSpellings(text: String) {
        // Given, When
        let sut = Version(text)

        // Then
        #expect(sut == nil)
    }

    // MARK: - Private
}
