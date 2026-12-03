//
//  Size.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

// A picture's width and height in media pixels, which a page of a PDF has in points, so they may be fractions.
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
