//
//  ClipBoxPlacement+Case.swift
//  FramesTests
//
//  Created by JSilver on 12/1/26.
//

@testable import Frames

extension ClipBoxPlacement {
    // MARK: - Property
    // The box its position or its placement places, nil for one its corner pin places.
    var box: ClipBox? {
        guard case let .box(box) = self else { return nil }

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
