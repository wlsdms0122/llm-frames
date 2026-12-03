//
//  SampledPicture.swift
//  Frames
//
//  Created by JSilver on 11/29/26.
//

// What a sampled frame shows: one frame of a pinned video, or a sequence's display list.
enum SampledPicture: Equatable, Sendable {
    case media(MediaFrame)
    case displayList(DisplayList)

    // MARK: - Property
    // The picture as a picture item draws it.
    var source: PictureItemSource {
        switch self {
        case let .media(frame):
            .media(.frame(frame))

        case let .displayList(list):
            .displayList(list)
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
