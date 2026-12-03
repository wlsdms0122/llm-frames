//
//  Size.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

// A size in pixels, of a picture drawn for a test.
struct Size: Equatable, Sendable {
    // MARK: - Property
    let width: Double
    let height: Double

    // MARK: - Initializer
    init(
        width: Double,
        height: Double
    ) {
        self.width = width
        self.height = height
    }

    // MARK: - Public
    // MARK: - Private
}
