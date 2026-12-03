//
//  StorylineContent.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// What a storyline clip shows as resolve found it: a solid's colour, keyframes in sequence time, which fills the frame,
// or its media with how its picture is placed and drawn.
enum StorylineContent: Equatable, Sendable {
    case solid(KeyframeTrack<Color>)
    case media(StorylineMedia, picture: StorylinePicture)

    // MARK: - Property
    // How its picture is placed and drawn, nil for a solid, which has no picture of its own.
    var picture: StorylinePicture? {
        guard case let .media(_, picture) = self else { return nil }

        return picture
    }

    // The plan of the nested sequence it shows, nil for a solid and a media file.
    var nested: SequencePlan? {
        guard case let .media(media, _) = self else { return nil }

        return media.nested
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
