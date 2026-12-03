//
//  MixedPicture.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// The mixed picture of frame i and frame i + 1 of pinned media, both read in one play and one reading, with the weight
// of frame i + 1, strictly between 0 and 1 (FRAMES-31 The picture). It exists only where the media holds frame i + 1.
package struct MixedPicture: Equatable, Sendable {
    // MARK: - Property
    package let frame: MediaFrame
    package let next: MediaFrame
    package let blend: FrameBlend

    // MARK: - Initializer
    // Nil where `frame` is a page, and where its media holds no frame after it, a still's one frame and the last
    // frame of a video or an image sequence.
    package init?(
        frame: MediaFrame,
        blend: FrameBlend
    ) {
        guard case let .frame(index) = frame.picture, index + 1 < frame.media.frameCount else { return nil }

        self.frame = frame
        self.next = MediaFrame(media: frame.media, index: index + 1, play: frame.play, reading: frame.reading)
        self.blend = blend
    }

    // MARK: - Public
    // MARK: - Private
}
