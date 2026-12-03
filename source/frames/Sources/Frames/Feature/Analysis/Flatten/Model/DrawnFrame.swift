//
//  DrawnFrame.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// The frame a picture of a media file draws, as `evaluate` and `locate` give it (FRAMES-23): the pinned file it is
// read from, an image sequence's frame file for one, the frame's pinned media time, 0 for an image and a page, which
// have one picture, the number of the page of a PDF it shows, nil for every other medium, and the frame after it with
// its weight where the picture is the mixed picture of the two, nil where it draws one frame (FRAMES-31).
package struct DrawnFrame: Equatable, Sendable {
    // MARK: - Property
    package let file: String
    package let mediaTime: Double
    package let page: Int?
    package let blend: DrawnFrameBlend?

    // MARK: - Initializer
    init(
        file: String,
        mediaTime: Double,
        page: Int? = nil,
        blend: DrawnFrameBlend? = nil
    ) {
        self.file = file
        self.mediaTime = mediaTime
        self.page = page
        self.blend = blend
    }

    // Frame i where the picture is the mixed picture of two frames, with frame i + 1 as its blend (FRAMES-31).
    init(_ placement: MediaPlacement) {
        let frame = placement.picture.frame
        let blend: DrawnFrameBlend? = if case let .mixed(mixed) = placement.picture { DrawnFrameBlend(mixed) } else { nil }
        self.init(
            file: frame.file.path,
            mediaTime: frame.mediaTime,
            page: frame.media.page,
            blend: blend
        )
    }

    // MARK: - Public
    // MARK: - Private
}
