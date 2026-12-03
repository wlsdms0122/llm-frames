//
//  ClipMotionSample+Rectangle.swift
//  FramesTests
//
//  Created by JSilver on 11/18/26.
//

@testable import Frames

// A sample of a thing that only moves and scales, read off its rectangle: its position the rectangle's centre and its
// scale the rectangle's width, since only the ratio of a scale to the reference frame's moves anything.
extension ClipMotionSample {
    // MARK: - Property
    // MARK: - Initializer
    init(
        time: Double,
        rectangle: Rectangle,
        rotation: Double = 0
    ) {
        self.init(time: time, position: rectangle.center, scale: rectangle.width, rotation: rotation)
    }

    // MARK: - Public
    // MARK: - Private
}
