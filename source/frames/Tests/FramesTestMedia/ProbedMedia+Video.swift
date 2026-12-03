//
//  ProbedMedia+Video.swift
//  FramesTestMedia
//
//  Created by JSilver on 11/30/26.
//

import Frames

extension ProbedMedia {
    // MARK: - Property
    // A video's facts, nil for an image and for sound.
    package var video: ProbedVideo? {
        guard case let .video(video) = self else { return nil }

        return video
    }

    // An image's facts, nil for a video and for sound.
    package var image: ProbedImage? {
        guard case let .image(image) = self else { return nil }

        return image
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
