//
//  ProbedMedia.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// The probed facts of one media file that is no PDF: an image's, a video's, or those of a file with sound and no
// picture, the format of its first sound track and its length in media time.
package enum ProbedMedia: Equatable, Sendable {
    case image(ProbedImage)
    case video(ProbedVideo)
    case sound(ProbedSound, duration: Double)

    // MARK: - Property
    package var kind: MediaKind {
        switch self {
        case .image:
            .image

        case .video:
            .video

        case .sound:
            .audio
        }
    }

    // Its length in media time, 0 for an image, which has no time.
    package var duration: Double {
        switch self {
        case .image:
            0

        case let .video(video):
            video.duration

        case let .sound(_, duration):
            duration
        }
    }

    // The size of its picture, nil for sound.
    package var size: Size? {
        switch self {
        case let .image(image):
            image.size

        case let .video(video):
            video.size

        case .sound:
            nil
        }
    }

    // The colour facts of its picture, nil for sound and where the decoder reads none.
    package var colorSpace: ProbedColorSpace? {
        switch self {
        case let .image(image):
            image.colorSpace

        case let .video(video):
            video.colorSpace

        case .sound:
            nil
        }
    }

    // The format of its first sound track, nil for an image and a video without sound.
    package var sound: ProbedSound? {
        switch self {
        case .image:
            nil

        case let .video(video):
            video.sound

        case let .sound(sound, _):
            sound
        }
    }

    package var hasSound: Bool {
        sound != nil
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
