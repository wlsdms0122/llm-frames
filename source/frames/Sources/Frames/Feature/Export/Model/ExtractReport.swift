//
//  ExtractReport.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// What `extract` wrote (FRAMES-23): `frames` each picture in time order, and `scale` the pictures' pixels per media
// pixel, the scale a page is drawn at, and 1 for every other medium and for a document, whose pictures are in the
// sequence's pixels.
package struct ExtractReport: Equatable, Sendable {
    // MARK: - Property
    package let scale: Double
    package let frames: [ExtractedFrame]

    // MARK: - Initializer
    init(
        scale: Double,
        frames: [ExtractedFrame]
    ) {
        self.scale = scale
        self.frames = frames
    }

    // MARK: - Public
    // MARK: - Private
}
