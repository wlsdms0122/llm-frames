//
//  ResolvedTransform.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// A clip placed by its box and moved by `scale` and `rotation`, keyframes in sequence time. `box` is nil for a shape
// placed by its area or its points and for a null placed by its area, whose geometry carries where it goes, and a
// title, a media clip, and a rect, ellipse or null given by `width` and `height` have one.
struct ResolvedTransform: Equatable, Sendable {
    // MARK: - Property
    let box: ResolvedBox?
    let scale: KeyframeTrack<Scale>
    let rotation: KeyframeTrack<Double>

    // MARK: - Initializer
    init(
        box: ResolvedBox?,
        scale: KeyframeTrack<Scale>,
        rotation: KeyframeTrack<Double>
    ) {
        self.box = box
        self.scale = scale
        self.rotation = rotation
    }

    // MARK: - Public
    // MARK: - Private
}
