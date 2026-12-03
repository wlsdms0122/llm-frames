//
//  ResolvedStoryline+ValueTime.swift
//  Frames
//
//  Created by JSilver on 11/21/26.
//

// The time a storyline entry's values are read at in a sample, by its own switch and held in its drawn range
// (FRAMES-29).
extension ResolvedStoryline {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func valueTime(
        ofEntry index: Int,
        in sample: SampleInstant
    ) -> SampleTime {
        sample.readTime(ownedBy: entries[index].isMotionBlurred, in: drawnRange(ofEntry: index))
    }

    // MARK: - Private
}
