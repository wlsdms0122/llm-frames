//
//  MotionSample.swift
//  Tracking
//
//  Created by JSilver on 11/29/26.
//

// The target's motion on the frame at `time`, in media seconds: `position` is the centroid of its quad there, in media
// pixels, and `scale` and `rotation`, in degrees clockwise positive, those of the similarity fitted from its quad on the
// frame at `--at` to its quad there. `quad` is its quad there where the tracker measures perspective, and nil where it
// does not, since the point tracker's quads are similarity images of the target, which the position, the scale and the
// rotation hold whole.
struct MotionSample: Equatable, Sendable {
    // MARK: - Property
    let time: Double
    let position: Point
    let scale: Double
    let rotation: Double
    let quad: Quad?

    // MARK: - Initializer
    init(
        time: Double,
        position: Point,
        scale: Double,
        rotation: Double,
        quad: Quad?
    ) {
        self.time = time
        self.position = position
        self.scale = scale
        self.rotation = rotation
        self.quad = quad
    }

    // MARK: - Public
    // MARK: - Private
}
