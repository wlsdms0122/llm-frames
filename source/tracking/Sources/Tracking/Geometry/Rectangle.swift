//
//  Rectangle.swift
//  Tracking
//
//  Created by JSilver on 11/15/26.
//

// A rectangle in media pixels, its top left corner and its size.
struct Rectangle: Equatable, Sendable {
    // MARK: - Property
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    var maxX: Double {
        x + width
    }

    var maxY: Double {
        y + height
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
    // MARK: - Private
}
