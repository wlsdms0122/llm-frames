//
//  StorylineMedia.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// The media a storyline clip shows as resolve found it: its media file, or the plan of the nested sequence a compound
// clip or a template instance shows.
enum StorylineMedia: Equatable, Sendable {
    case file(MediaFile)
    case nested(SequencePlan)

    // MARK: - Property
    var nested: SequencePlan? {
        guard case let .nested(nested) = self else { return nil }

        return nested
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
