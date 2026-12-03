//
//  TargetTracker.swift
//  Tracking
//
//  Created by JSilver on 11/19/26.
//

import ToolSupport

// Tracks a target in a video or an image sequence with a tracker, which reads only the media's pixels. The tracker
// is given the target's quad where it lies inside the picture, and otherwise the rectangle that bounds the part
// inside, and each quad r it reports for what it was given, g, is carried to the whole target by H(g → r). A target
// with no part inside is tracked on no frame. A frame whose carried quad is not strictly convex, or runs the other
// way round than the target, is not tracked, and neither is one whose confidence lies below the least where tracking
// stops below it, and the track ends before it in that direction. A direction that ends before the frames of the range
// do ends where the first frame past the last tracked lies, which the tracker lost the target on or which lies below
// the least.
struct TargetTracker: Sendable {
    // MARK: - Property
    private let tracker: any Tracker

    // MARK: - Initializer
    init(tracker: any Tracker) {
        self.tracker = tracker
    }

    // MARK: - Public
    // `pictures` are those of the frames of `medium`. `minimumConfidence` stops tracking where a frame's confidence
    // lies below it, nil going on whatever the confidence. The ends are those of the directions that end before the
    // frames of `range` do, in time order.
    func track(
        _ target: Quad,
        in medium: MediumFrames,
        pictures: any PictureSource,
        atMediaTime time: Double,
        over range: ClosedRange<Double>,
        stoppingBelow minimumConfidence: Double? = nil
    ) throws -> (frames: [TrackedFrame], ends: [TrackEnd]) {
        guard let orientation = target.orientation, let given = given(target, in: medium.picture) else {
            return ([], [])
        }

        let frames = try tracker.track(given, in: pictures, atFrame: medium.frameIndex(at: time), over: range)
        let carried = given == target
            ? frames.map { frame in (frame: frame, quad: Optional(frame.quad)) }
            : frames.map { frame in
                (frame: frame, quad: Homography(from: given, to: frame.quad).flatMap { $0.apply(to: target) })
            }

        return tracked(
            carried,
            from: time,
            asked: medium.frameTimes.filter { range.contains($0) },
            orientation: orientation,
            stoppingBelow: minimumConfidence
        )
    }

    // MARK: - Private
    // What the tracker is given: the target inside the picture, or the rectangle bounding its part inside.
    private func given(
        _ target: Quad,
        in picture: Rectangle
    ) -> Quad? {
        guard !target.isInside(picture) else { return target }

        return target.bounds(inside: picture).map(Quad.init)
    }

    // The frames walked out from the one shown at `time`, in each direction up to the first whose quad is not strictly
    // convex or runs the other way round than the target, or whose confidence lies below `minimumConfidence`, and the
    // ends of the directions that stop before the first or the last of `times`, the media times of the frames asked.
    private func tracked(
        _ frames: [(frame: TrackedFrame, quad: Quad?)],
        from time: Double,
        asked times: [Double],
        orientation: Orientation,
        stoppingBelow minimumConfidence: Double?
    ) -> (frames: [TrackedFrame], ends: [TrackEnd]) {
        let isCarried = { (index: Int) in frames[index].quad?.orientation == orientation }
        let isBelow = { (index: Int) in minimumConfidence.map { frames[index].frame.confidence < $0 } ?? false }
        let isTracked = { (index: Int) in isCarried(index) && !isBelow(index) }
        guard
            let start = frames.lastIndex(where: { $0.frame.time.roundedTime <= time.roundedTime })
                ?? frames.indices.first,
            isTracked(start)
        else {
            return ([], [])
        }

        var first = start
        while first > frames.startIndex, isTracked(first - 1) {
            first -= 1
        }
        var last = start
        while last < frames.endIndex - 1, isTracked(last + 1) {
            last += 1
        }

        // The end at `time`, the frame past the last tracked, which is the frame at `index` where the tracker gave it.
        let end = { (time: Double?, index: Int) -> TrackEnd? in
            time.map { time in
                let isBelow = frames.indices.contains(index) && isCarried(index) && isBelow(index)
                return TrackEnd(time: time, reason: isBelow ? .belowConfidence : .lost)
            }
        }
        let ends = [
            end(times.last { $0.roundedTime < frames[first].frame.time.roundedTime }, first - 1),
            end(times.first { $0.roundedTime > frames[last].frame.time.roundedTime }, last + 1)
        ]

        return (
            frames[first...last].compactMap { carried in
                carried.quad.map { quad in
                    TrackedFrame(time: carried.frame.time, quad: quad, confidence: carried.frame.confidence)
                }
            },
            ends.compactMap { $0 }
        )
    }
}
