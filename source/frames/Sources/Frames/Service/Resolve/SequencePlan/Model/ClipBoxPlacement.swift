//
//  ClipBoxPlacement.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// How a connected or sequence clip's box is placed, with keyframes in sequence time: by its position or its placement,
// which the box holds, or by its corner pin, which places that box. A title, a media clip, and a rect, an ellipse or a
// null given by `width` and `height` have a box, and but for a null may have a corner pin in place of a position.
enum ClipBoxPlacement: Equatable, Sendable {
    case box(ClipBox)
    case cornerPin(ClipCornerPin)

    // MARK: - Property
    // The size of the box.
    var size: Size {
        switch self {
        case let .box(box):
            box.size

        case let .cornerPin(pin):
            pin.size
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
