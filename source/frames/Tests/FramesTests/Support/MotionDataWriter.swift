//
//  MotionDataWriter.swift
//  FramesTests
//
//  Created by JSilver on 11/28/26.
//

@testable import Frames

// Writes the motion data of a thing that moves on the frames of each file. On each frame whose media time lies in the
// file's covered range, the thing has moved by `drift` per media second from where it was on the frame the data's
// `time` names, grown by `growth` of its size per media second and turned by `turn` degrees clockwise per media second
// about its quad's centroid, so a test tells which sample was given. A sample's position is the moved centroid, its
// scale 1 plus the growth and its rotation the turn, and with `hasQuads` its quad is the quad carried by that motion.
// The samples make one span, out to the first frame outside the covered range in each direction.
struct MotionDataWriter {
    // MARK: - Property
    let frameTimes: [String: [Double]]
    let covered: [String: ClosedRange<Double>]
    let drift: Point
    let growth: Double
    let turn: Double
    let hasQuads: Bool

    // MARK: - Initializer
    init(
        frameTimes: [String: [Double]],
        covered: [String: ClosedRange<Double>] = [:],
        drift: Point = Point(x: 0, y: 0),
        growth: Double = 0,
        turn: Double = 0,
        hasQuads: Bool = false
    ) {
        self.frameTimes = frameTimes
        self.covered = covered
        self.drift = drift
        self.growth = growth
        self.turn = turn
        self.hasQuads = hasQuads
    }

    // MARK: - Public
    // The motion data of the thing whose quad on the frame of `path` shown at `time` is `quad`, its `time` naming that
    // frame, with a sample on each frame around it within `range`, out to the first frame outside the covered range in
    // each direction.
    func data(
        _ quad: Quad,
        in path: String,
        atMediaTime time: Double,
        over range: ClosedRange<Double> = -Double.infinity...Double.infinity
    ) -> String {
        [samples(of: quad, in: path, atMediaTime: time, over: range)].motionData(time: time)
    }

    // The same writer with a quad on every sample, as a corner pin takes it.
    func withQuads() -> MotionDataWriter {
        MotionDataWriter(
            frameTimes: frameTimes,
            covered: covered,
            drift: drift,
            growth: growth,
            turn: turn,
            hasQuads: true
        )
    }

    // MARK: - Private
    private func samples(
        of quad: Quad,
        in path: String,
        atMediaTime time: Double,
        over range: ClosedRange<Double>
    ) -> [ClipMotionSample] {
        let times = frameTimes[path] ?? []
        let shown = times.last { $0 <= time } ?? times.first ?? time
        let covered = covered[path] ?? -Double.infinity...Double.infinity
        guard covered.contains(shown) else { return [] }

        let index = times.firstIndex(of: shown) ?? 0
        let after = times[index...].prefix { range.contains($0) && covered.contains($0) || $0 == shown }
        let before = times[..<index].reversed().prefix { range.contains($0) && covered.contains($0) }

        let centroid = quad.centroid
        return (before.reversed() + after).map { frameTime in
            let elapsed = frameTime - shown
            let offset = Point(x: drift.x * elapsed, y: drift.y * elapsed)
            let motion = AffineTransform(scale: 1 + growth * elapsed, about: centroid)
                .concatenating(AffineTransform(rotation: turn * elapsed, about: centroid))
                .concatenating(AffineTransform(translation: offset))

            return ClipMotionSample(
                time: frameTime,
                position: Point(x: centroid.x + offset.x, y: centroid.y + offset.y),
                scale: 1 + growth * elapsed,
                rotation: turn * elapsed,
                quad: hasQuads ? quad.applying(motion) : nil
            )
        }
    }
}
