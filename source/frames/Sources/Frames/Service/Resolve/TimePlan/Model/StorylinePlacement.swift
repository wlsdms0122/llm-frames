//
//  StorylinePlacement.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// How a storyline clip's box is placed in the frame: by its position and anchor, which `scale` and `rotation` move it
// about, 1 and 0 when not written, or by its corner pin (FRAMES-27). Keyframes are in sequence time.
enum StorylinePlacement: Equatable, Sendable {
    case transform(box: ClipBox, scale: PropertyValue<Scale>, rotation: PropertyValue<Double>)
    case cornerPin(ClipCornerPin)

    // MARK: - Property
    // The size of the box its picture fills.
    var size: Size {
        switch self {
        case let .transform(box, _, _):
            box.size

        case let .cornerPin(pin):
            pin.size
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
