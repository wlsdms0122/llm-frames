//
//  ClipMotionSample+Quad.swift
//  FramesTests
//
//  Created by JSilver on 11/28/26.
//

@testable import Frames

// A sample of a plane read off its quad, as a corner pin takes it: its position the quad's centroid, its scale 1 and its
// rotation 0, so its motion is a translation and its quad gives the homography.
extension ClipMotionSample {
    // MARK: - Property
    // MARK: - Initializer
    init(
        time: Double,
        quad: Quad
    ) {
        self.init(time: time, position: quad.centroid, quad: quad)
    }

    // MARK: - Public
    // MARK: - Private
}
