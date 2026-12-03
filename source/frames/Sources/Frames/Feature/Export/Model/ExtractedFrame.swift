//
//  ExtractedFrame.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// One picture `extract` wrote: `file` the absolute path of its PNG, and `time` the time of the frame it shows, for a
// document the sequence time it is drawn at, and for a medium the media time of the frame, 0 for a still and a page.
package struct ExtractedFrame: Equatable, Sendable {
    // MARK: - Property
    package let time: Double
    package let file: String

    // MARK: - Initializer
    init(
        time: Double,
        file: String
    ) {
        self.time = time
        self.file = file
    }

    // MARK: - Public
    // MARK: - Private
}
