//
//  Rectangle.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

// A rectangle from its top left corner, in the pixels of the picture it lies in.
struct Rectangle: Equatable, Sendable {
    // MARK: - Property
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    var centerY: Double {
        y + height / 2
    }

    // MARK: - Initializer
    init(
        x: Double,
        y: Double,
        width: Double,
        height: Double
    ) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    // MARK: - Public
    // The rectangle with every coordinate divided by `scale`, the pixels per media pixel of the picture it lies in.
    func divided(by scale: Double) -> Rectangle {
        Rectangle(x: x / scale, y: y / scale, width: width / scale, height: height / scale)
    }

    // MARK: - Private
}
