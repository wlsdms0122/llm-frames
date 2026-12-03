//
//  ResolvedClip+CornerPin.swift
//  Frames
//
//  Created by JSilver on 11/21/26.
//

// A clip's corner pin at a time (FRAMES-27), in the space its corner pin is written in. Q'(t) is its keyframes, each
// brought back to the reference frame at its own time when its motion is on its parent's media, as
// `ClipMotion.broughtBack` brings it back, a static one being on the reference frame already, then each clip area taken
// at the time and the keyframes interpolated point by point; a corner pin without motion is Q(t), its keyframes
// interpolated. Its corner pin bounds bound Q'(t). The corner pin its group carries is Q(t) = M(t)⁻¹ H(t) Q'(t), inside
// the clip's transform M(t), and it draws nothing where its box has no area, a corner of Q'(t) does not lie in front of
// the horizon of H(t), or H(t) Q'(t) is not strictly convex. Q'(t) is read at the time's instant on T's side of its
// jumps, and H(t) and M(t) are those of the media frame shown at T, the time's `frameTime`, as every carried value is
// carried (FRAMES-29). `clock` is the clock of the motion's media.
extension ResolvedClip {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func writtenCornerPin(
        _ cornerPin: ResolvedCornerPin,
        areas: ClipAreaSampler?,
        clock: MediaClock?,
        at time: SampleTime
    ) -> Quad {
        let brought = cornerPin.points.carried(
            keyframe: { points, at in broughtBack(points, on: clock, at: at) },
            onReferenceFrame: { $0 }
        )
        let keyframes = areas?.quads(of: brought, at: time) ?? brought.mapValues { $0.sampled(\.fixed) }
        return keyframes.value(at: time)
    }

    func cornerPinBounds(
        _ cornerPin: ResolvedCornerPin,
        areas: ClipAreaSampler?,
        clock: MediaClock?,
        at time: SampleTime
    ) -> Rectangle {
        Rectangle(bounding: writtenCornerPin(cornerPin, areas: areas, clock: clock, at: time).corners)
    }

    // Nil where the corner pin draws nothing at the time, `box` being the size of the clip's box B there.
    func drawnCornerPin(
        _ cornerPin: ResolvedCornerPin,
        box: Size,
        areas: ClipAreaSampler?,
        clock: MediaClock?,
        at time: SampleTime
    ) -> Quad? {
        guard box.width > 0, box.height > 0 else { return nil }

        let written = writtenCornerPin(cornerPin, areas: areas, clock: clock, at: time)
        guard let motion = parentMotion, let clock else { return written.isStrictlyConvex ? written : nil }

        let clipMotion = motion.motion
        let sample = clipMotion.sample(atMediaTime: clock.mediaTime(atSequenceTime: time.frameTime))
        // The homography of data without quads is the motion, which has no horizon, so any quad tests in front.
        guard
            let homography = clipMotion.homography(on: sample),
            let carried = homography.apply(to: written, inFrontOf: clipMotion.reference.quad ?? written),
            carried.isStrictlyConvex
        else {
            return nil
        }

        let similarity = Similarity(from: clipMotion.reference, to: sample)
        return Quad(
            topLeft: similarity.bringBack(carried.topLeft),
            topRight: similarity.bringBack(carried.topRight),
            bottomRight: similarity.bringBack(carried.bottomRight),
            bottomLeft: similarity.bringBack(carried.bottomLeft)
        )
    }

    // MARK: - Private
    // A keyframe brought back to the reference frame at its own time, corner by corner, where the clip's motion is on
    // its parent's media; resolve has checked that every keyframe comes back.
    private func broughtBack(
        _ points: GeometryQuad,
        on clock: MediaClock?,
        at time: Double
    ) -> GeometryQuad {
        guard let motion = parentMotion, let clock else { return points }

        return motion.motion.broughtBack(points, atMediaTime: clock.mediaTime(atSequenceTime: time)) ?? points
    }
}
