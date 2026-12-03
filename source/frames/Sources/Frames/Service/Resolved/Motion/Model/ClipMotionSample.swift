//
//  ClipMotionSample.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// One sample of a clip's motion (FRAMES-12 Motion data): on the frame of the motion's media its `time` names, in media
// seconds, `position` is where a point of the moving thing is in media pixels, `scale` its size and `rotation` its turn
// in degrees, clockwise positive. `quad` is its quad on that frame, top left, top right, bottom right and bottom left,
// and nil on every sample of data that holds no quads.
package struct ClipMotionSample: Equatable, Sendable {
    // MARK: - Property
    package let time: Double
    package let position: Point
    package let scale: Double
    package let rotation: Double
    package let quad: Quad?

    // MARK: - Initializer
    package init(
        time: Double,
        position: Point,
        scale: Double = 1,
        rotation: Double = 0,
        quad: Quad? = nil
    ) {
        self.time = time
        self.position = position
        self.scale = scale
        self.rotation = rotation
        self.quad = quad
    }

    // MARK: - Public
    // The same sample on the frame at `time`.
    func at(_ time: Double) -> ClipMotionSample {
        ClipMotionSample(time: time, position: position, scale: scale, rotation: rotation, quad: quad)
    }

    // The sample on the frame at media time `time` between this sample and `next`: position, scale, rotation and each
    // corner of the quad linear in media time (FRAMES-12 The motion).
    func interpolated(
        to next: ClipMotionSample,
        at time: Double
    ) -> ClipMotionSample {
        let progress = next.time == self.time ? 0 : (time - self.time) / (next.time - self.time)
        let quad = quad.flatMap { quad in next.quad.map { Quad.interpolate(from: quad, to: $0, progress: progress) } }

        return ClipMotionSample(
            time: time,
            position: .interpolate(from: position, to: next.position, progress: progress),
            scale: scale + (next.scale - scale) * progress,
            rotation: rotation + (next.rotation - rotation) * progress,
            quad: quad
        )
    }

    // MARK: - Private
}
