//
//  StorylineClip+ReferenceFrame.swift
//  Frames
//
//  Created by JSilver on 11/21/26.
//

// A storyline clip with `motion` has its motion on its own media, so its crop is a carried value (FRAMES-12 The
// motion), true on the reference frame where it is written without keyframes.
extension StorylineClip {
    // MARK: - Property
    var isCropOnReferenceFrame: Bool {
        guard motion != nil, case .value = crop else { return false }

        return true
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
