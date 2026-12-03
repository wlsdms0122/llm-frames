//
//  TextOrientation+VerticalOrientation.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// How an orientation stands each character of a vertical line, by the character's Vertical_Orientation.
extension TextOrientation {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // Whether `character` stands upright in a vertical line, under `mixed` by its Vertical_Orientation.
    func isUpright(_ character: Character) -> Bool {
        switch self {
        case .mixed:
            return VerticalOrientation(character).isUpright

        case .upright:
            return true

        case .sideways:
            return false
        }
    }

    // Whether `character` is set in its face's vertical forms in a vertical line: an upright character but, under
    // `upright`, one whose Vertical_Orientation is R, which stands in its face's horizontal form.
    func isInVerticalForms(_ character: Character) -> Bool {
        isUpright(character) && VerticalOrientation(character).isUpright
    }

    // MARK: - Private
}
