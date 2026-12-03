//
//  Rectangle+NormalizedRect.swift
//  OCR
//
//  Created by JSilver on 11/16/26.
//

import CoreGraphics

// Vision's normalized rects are fractions of the picture from its bottom left, and rectangles are in pixels from its
// top left.
extension Rectangle {
    // MARK: - Property
    // MARK: - Initializer
    init(
        normalizedRect rect: CGRect,
        width: Int,
        height: Int
    ) {
        self.init(
            x: rect.minX * Double(width),
            y: (1 - rect.maxY) * Double(height),
            width: rect.width * Double(width),
            height: rect.height * Double(height)
        )
    }

    // MARK: - Public
    // MARK: - Private
}
