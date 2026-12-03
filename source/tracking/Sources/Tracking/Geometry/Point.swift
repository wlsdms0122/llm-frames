//
//  Point.swift
//  Tracking
//
//  Created by JSilver on 11/15/26.
//

// A point in media pixels, x right and y down from the picture's top left.
struct Point: Equatable, Sendable {
    // MARK: - Property
    let x: Double
    let y: Double

    // MARK: - Initializer
    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    // MARK: - Public
    // MARK: - Private
}
