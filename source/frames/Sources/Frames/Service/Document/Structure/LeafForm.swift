//
//  LeafForm.swift
//  Frames
//
//  Created by JSilver on 11/19/26.
//

// The form a leaf's value takes. Numbers, colours, fixed-length number lists, corner radii and gradient radii are
// timed; names, booleans, files and static numbers, which decide faces, shaping or line breaks, are static. Corner
// radii are one number for every corner or four, `[topLeft, topRight, bottomRight, bottomLeft]`, and resolve gives them
// as four (FRAMES-11 Shapes). A gradient radius is a number, a circle, or a pair `[rx, ry]`, an ellipse: two forms of
// the value, which its keyframes do not mix (FRAMES-11 Gradients).
enum LeafForm: Equatable, Sendable {
    case number
    case color
    case numbers(count: Int)
    case corners
    case gradientRadius
    case name
    case boolean
    case file
    case staticNumber

    // MARK: - Property
    var isTimed: Bool {
        switch self {
        case .number, .color, .numbers, .corners, .gradientRadius:
            true

        case .name, .boolean, .file, .staticNumber:
            false
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // The name of the form a value of a leaf of two forms takes, which every value of the leaf takes alike, and nil for
    // a leaf of one form.
    func name(of value: JSONValue) -> String? {
        switch self {
        case .gradientRadius:
            value.arrayValue == nil ? "number" : "pair"

        case .number, .color, .numbers, .corners, .name, .boolean, .file, .staticNumber:
            nil
        }
    }

    // MARK: - Private
}
