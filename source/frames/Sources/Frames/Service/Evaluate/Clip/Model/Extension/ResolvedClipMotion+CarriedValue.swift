//
//  ResolvedClipMotion+CarriedValue.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// Each keyframe of a carried value is brought back through the motion at its own `at` to the reference frame, in the
// media pixels of the motion's media, and interpolated there. A value true on the reference frame is not brought back,
// since the motion is the identity there. `transform` carries the reference frame to the frame shown at a time. The
// motion that carries a value is the motion of the media frame shown at T, the time's `frameTime`, so it adds no blur
// inside a frame (FRAMES-29).
extension ResolvedClipMotion {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func area(
        of keyframes: CarriedValue<Rectangle>,
        on clock: MediaClock,
        at time: SampleTime
    ) -> Rectangle {
        broughtBack(keyframes, on: clock) { $0.bringBack($1) }.value(at: time)
    }

    func point(
        of keyframes: CarriedValue<Point>,
        on clock: MediaClock,
        at time: SampleTime
    ) -> Point {
        broughtBack(keyframes, on: clock) { $0.bringBack($1) }.value(at: time)
    }

    // A path's tangent is an offset, brought back by the motion's linear part alone (FRAMES-12 The motion).
    func offset(
        of keyframes: CarriedValue<Point>,
        on clock: MediaClock,
        at time: SampleTime
    ) -> Point {
        broughtBack(keyframes, on: clock) { $0.bringBack(offset: $1) }.value(at: time)
    }

    // A mask's box size and corner radii are divided by the motion's scale, and its feather is in output pixels and is
    // not brought back.
    func masks(
        of masks: [ResolvedMask],
        on clock: MediaClock,
        at time: SampleTime
    ) -> [MaskSample] {
        let motion = { (time: Double) in self.similarity(atMediaTime: clock.mediaTime(atSequenceTime: time)) }

        return masks.map { mask in
            mask.carried(
                area: { area, time, _ in time.map { motion($0).bringBack(area) } ?? area },
                point: { point, time, _ in time.map { motion($0).bringBack(point) } ?? point },
                tangent: { tangent, time in time.map { motion($0).bringBack(offset: tangent) } ?? tangent },
                scale: { time in time.map { 1 / motion($0).scale } ?? 1 }
            ).sampled(at: time)
        }
    }

    // A crop is an upright region of its media, so it takes the motion's translation and scale and not its rotation,
    // and the interpolated crop is carried by the motion at the time.
    func crop(
        of keyframes: CarriedValue<Crop>,
        on clock: MediaClock,
        at time: SampleTime
    ) -> Rectangle {
        let brought = broughtBack(keyframes, on: clock) { motion, crop in Crop(motion.upright.bringBack(crop.rectangle)) }

        return uprightMotion(on: clock, at: time.frameTime).carry(brought.value(at: time).rectangle)
    }

    func transform(
        on clock: MediaClock,
        at time: SampleTime
    ) -> AffineTransform {
        similarity(atMediaTime: clock.mediaTime(atSequenceTime: time.frameTime)).transform
    }

    // MARK: - Private
    private func broughtBack<Value>(
        _ keyframes: CarriedValue<Value>,
        on clock: MediaClock,
        by bringBack: (Similarity, Value) -> Value
    ) -> CarriedValue<Value> {
        keyframes.carried(
            keyframe: { value, at in bringBack(similarity(atMediaTime: clock.mediaTime(atSequenceTime: at)), value) },
            onReferenceFrame: { $0 }
        )
    }

    private func uprightMotion(
        on clock: MediaClock,
        at time: Double
    ) -> Similarity {
        similarity(atMediaTime: clock.mediaTime(atSequenceTime: time)).upright
    }
}
