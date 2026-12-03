//
//  ResolvedMediaContent.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// What a storyline entry or media clip shows: pinned media, or the nested resolved sequence of a compound clip, a
// template instance or a document named by its file, in place of a file.
enum ResolvedMediaContent: Equatable, Sendable {
    case pinned(PinnedMedia)
    case nested(ResolvedSequence)

    // MARK: - Property
    // The media times a picture exists at: the pinned frame times, or a nested sequence's `[0, duration)`. Nil for
    // pinned media without frame times, a still and a page, which go on, and a video whose picture track presents no
    // frame.
    var frameTimestamps: FrameTimestamps? {
        switch self {
        case let .pinned(media):
            media.frameTimes.flatMap(FrameTimestamps.init(frameTimes:))

        case let .nested(sequence):
            .sequence(duration: sequence.format.duration)
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
