//
//  DrawnFrameBlend.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// The second frame of the mixed picture a picture of a media file draws, as `evaluate` and `locate` give it under
// `frameBlend` (FRAMES-23): the pinned file frame i + 1 is read from, an image sequence's frame file for one and the
// video's own file for a video, its pinned media time, and its weight in the mix (FRAMES-31 The picture).
package struct DrawnFrameBlend: Equatable, Sendable {
    // MARK: - Property
    package let file: String
    package let mediaTime: Double
    package let weight: Double

    // MARK: - Initializer
    init(
        file: String,
        mediaTime: Double,
        weight: Double
    ) {
        self.file = file
        self.mediaTime = mediaTime
        self.weight = weight
    }

    init(_ mixed: MixedPicture) {
        self.init(file: mixed.next.file.path, mediaTime: mixed.next.mediaTime, weight: mixed.blend.weight)
    }

    // MARK: - Public
    // MARK: - Private
}
