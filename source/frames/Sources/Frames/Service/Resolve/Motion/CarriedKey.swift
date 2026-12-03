//
//  CarriedKey.swift
//  Frames
//
//  Created by JSilver on 11/21/26.
//

// A key of the geometry of a clip with `motion` whose values its motion carries (FRAMES-12 The motion): on its own
// media its crop and mask, and on its parent's media its area, points, position and corner pin, and a shape's or an
// adjustment's mask.
enum CarriedKey: Hashable, Sendable {
    case area
    case points
    case position
    case cornerPin
    case crop
    case mask

    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
