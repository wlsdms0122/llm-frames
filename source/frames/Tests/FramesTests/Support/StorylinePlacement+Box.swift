//
//  StorylinePlacement+Box.swift
//  FramesTests
//
//  Created by JSilver on 11/30/26.
//

@testable import Frames

extension StorylinePlacement {
    // MARK: - Property
    // The box its position and anchor place, nil for one its corner pin places.
    var box: ClipBox? {
        guard case let .transform(box, _, _) = self else { return nil }

        return box
    }

    var cornerPin: ClipCornerPin? {
        guard case let .cornerPin(pin) = self else { return nil }

        return pin
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
