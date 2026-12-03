//
//  SourcePicture.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// The picture a media source of a display list shows (FRAMES-20): one frame of pinned media or a page of a PDF alone,
// or the mixed picture of frame i and frame i + 1 (FRAMES-31 The picture). The display list writes both as a source of
// kind `media`, the second with its `frameBlend`.
package enum SourcePicture: Equatable, Sendable {
    case frame(MediaFrame)
    case mixed(MixedPicture)

    // MARK: - Property
    // The frame the source shows for every rule but the mix: the frame or page alone, or frame i of the mixed picture,
    // whose clip motion, corner pin and media time the commands report are frame i's (FRAMES-31 The picture).
    package var frame: MediaFrame {
        switch self {
        case let .frame(frame):
            frame

        case let .mixed(mixed):
            mixed.frame
        }
    }

    // The media frames the decoder is asked for to show the picture, in the order they are read: the one frame or page,
    // or frame i and then frame i + 1 in one play (FRAMES-21 Rules).
    package var frames: [MediaFrame] {
        switch self {
        case let .frame(frame):
            [frame]

        case let .mixed(mixed):
            [mixed.frame, mixed.next]
        }
    }

    // MARK: - Initializer
    // The picture shown at `mediaTime`: the frame whose interval holds it, mixed with the frame after it where
    // `isBlended`, a clip's `frameBlending`, and the media time lies strictly between their timestamps.
    init(
        media: PinnedMedia,
        mediaTime: Double,
        play: MediaPlay,
        reading: PictureReading,
        isBlended: Bool
    ) {
        let pick = media.framePick(at: mediaTime)
        let frame = MediaFrame(media: media, index: pick.index, play: play, reading: reading)
        guard isBlended, let blend = pick.blend, let mixed = MixedPicture(frame: frame, blend: blend) else {
            self = .frame(frame)
            return
        }

        self = .mixed(mixed)
    }

    // MARK: - Public
    // MARK: - Private
}
