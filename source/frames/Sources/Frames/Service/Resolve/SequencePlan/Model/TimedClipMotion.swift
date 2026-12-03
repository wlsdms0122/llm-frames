//
//  TimedClipMotion.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// A connected or sequence clip's motion with the motion's media, its own or its parent's: the video file the motion
// lies on, and the clock of that media's clip, which gives the media time it shows at a sequence time. A clip with its
// motion on its parent's media has keyframes where they lie on the frame at their own `at`, and each is brought back
// through the motion at the media time there to where it lies on the reference frame, as its evaluation brings them
// back. A value true on the reference frame is not brought back.
struct TimedClipMotion: Equatable, Sendable {
    // MARK: - Property
    let motion: ClipMotion
    let file: MediaFile
    let clock: MediaClock

    // MARK: - Initializer
    init(
        motion: ClipMotion,
        file: MediaFile,
        clock: MediaClock
    ) {
        self.motion = motion
        self.file = file
        self.clock = clock
    }

    // MARK: - Public
    func similarity(at time: Double) -> Similarity {
        motion.similarity(atMediaTime: clock.mediaTime(atSequenceTime: time))
    }

    func homography(at time: Double) -> Homography? {
        motion.homography(atMediaTime: clock.mediaTime(atSequenceTime: time))
    }

    // A clip area is the named clip's box at each instant evaluated, so it is not brought back.
    func area(_ keyframes: CarriedValue<GeometryArea>) -> CarriedValue<GeometryArea> {
        broughtBack(keyframes) { motion, area in area.map { motion.bringBack($0) } }
    }

    func position(_ keyframes: CarriedValue<GeometryPoint>) -> CarriedValue<GeometryPoint> {
        broughtBack(keyframes) { motion, point in point.map { motion.bringBack($0) } }
    }

    // A path's tangents are offsets, brought back by the motion's linear part (FRAMES-12 The motion).
    func vertices(
        _ vertices: [PathVertex<CarriedValue<GeometryPoint>, CarriedValue<Point>>]
    ) -> [PathVertex<CarriedValue<GeometryPoint>, CarriedValue<Point>>] {
        vertices.map { vertex in
            vertex.map(
                vertex: position,
                tangent: { tangent in broughtBack(tangent) { motion, offset in motion.bringBack(offset: offset) } }
            )
        }
    }

    // MARK: - Private
    private func broughtBack<Value>(
        _ keyframes: CarriedValue<Value>,
        by bringBack: (Similarity, Value) -> Value
    ) -> CarriedValue<Value> {
        keyframes.carried(keyframe: { value, at in bringBack(similarity(at: at), value) }, onReferenceFrame: { $0 })
    }
}
