//
//  TrackReport.swift
//  Tracking
//
//  Created by JSilver on 11/17/26.
//

// What the tool tracked: `time` is the media time of `--at`, and `samples` the target's motion on every frame the
// tracker tracked it on, in time order, the frame at `--at` among them, which motion data holds (FRAMES-12 Motion
// data). A tracker walks out from that frame to where it loses the target in each direction, so the frames tracked
// are neighbours and their samples are one span. `confidences` holds each sample's frame's confidence, in the order of
// `samples`, and `lowConfidence` the runs of neighbouring frames tracked whose confidence lies below the least asked,
// each from the media time of its first frame to that of its last, in time order. `ends` holds where the walk ended in
// each direction that ended before the frames asked did, in time order.
struct TrackReport: Equatable, Sendable {
    // MARK: - Property
    let time: Double
    let samples: [MotionSample]
    let confidences: [Double]
    let lowConfidence: [ClosedRange<Double>]
    let ends: [TrackEnd]

    // MARK: - Initializer
    init(
        time: Double,
        samples: [MotionSample],
        confidences: [Double],
        lowConfidence: [ClosedRange<Double>] = [],
        ends: [TrackEnd] = []
    ) {
        self.time = time
        self.samples = samples
        self.confidences = confidences
        self.lowConfidence = lowConfidence
        self.ends = ends
    }

    // The samples of the frames tracked, in time order. `reference` indexes the frame at `--at`, whose quad each frame's
    // is fitted from, so its sample has the scale 1 and the rotation 0 exactly and its position is that quad's centroid,
    // which the fit takes to each frame's centroid. A rotation is taken by whole turns to the one nearest the rotation of
    // the frame beside it towards the reference frame, so a target that turns past half a turn goes on turning in the
    // samples, as a span interpolates between them. `holdsQuads` keeps each frame's quad in its sample, and
    // `minimumConfidence` is the least confidence asked.
    init(
        time: Double,
        frames: [TrackedFrame],
        reference: Int,
        holdsQuads: Bool,
        minimumConfidence: Double,
        ends: [TrackEnd] = []
    ) {
        let target = frames[reference].quad.corners
        let motions = frames.map { frame in TrackMotion(from: target, to: frame.quad.corners) }
        var rotations = motions.map(\.rotation)
        for index in stride(from: reference + 1, to: frames.count, by: 1) {
            rotations[index] = Self.turn(rotations[index], nearest: rotations[index - 1])
        }
        for index in stride(from: reference - 1, through: 0, by: -1) {
            rotations[index] = Self.turn(rotations[index], nearest: rotations[index + 1])
        }

        self.init(
            time: time,
            samples: frames.indices.map { index in
                MotionSample(
                    time: frames[index].time,
                    position: frames[index].quad.centroid,
                    scale: motions[index].scale,
                    rotation: rotations[index],
                    quad: holdsQuads ? frames[index].quad : nil
                )
            },
            confidences: frames.map(\.confidence),
            lowConfidence: Self.runs(of: frames) { $0.confidence < minimumConfidence },
            ends: ends
        )
    }

    // MARK: - Public
    // MARK: - Private
    // The runs of neighbouring frames that `isIn` holds for, each from its first frame's time to its last's.
    private static func runs(
        of frames: [TrackedFrame],
        where isIn: (TrackedFrame) -> Bool
    ) -> [ClosedRange<Double>] {
        var runs: [ClosedRange<Double>] = []
        for index in frames.indices where isIn(frames[index]) {
            if index > frames.startIndex, isIn(frames[index - 1]), let last = runs.last {
                runs[runs.count - 1] = last.lowerBound...frames[index].time
            } else {
                runs.append(frames[index].time...frames[index].time)
            }
        }

        return runs
    }

    // The angle moved by whole turns to the one nearest another, in degrees.
    private static func turn(
        _ angle: Double,
        nearest other: Double
    ) -> Double {
        angle + 360 * ((other - angle) / 360).rounded()
    }
}
