//
//  FrameBlend.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// The weight w of frame i + 1 in the mixed picture a clip with `frameBlending` shows at a media time between the
// timestamps of frame i and frame i + 1, strictly between 0 and 1 (FRAMES-31 The picture). Where w would be 0, at a
// timestamp, before the first frame and at the last, the picture is frame i alone and there is no blend. `FramePick`
// gives it at a media time.
package struct FrameBlend: Equatable, Sendable {
    // MARK: - Property
    package let weight: Double

    // MARK: - Initializer
    // Nil for a weight that is not strictly between 0 and 1.
    package init?(weight: Double) {
        guard weight > 0, weight < 1 else { return nil }

        self.weight = weight
    }

    // MARK: - Public
    // MARK: - Private
}
