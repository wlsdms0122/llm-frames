//
//  PlanarTracker.swift
//  Tracking
//
//  Created by JSilver on 11/22/26.
//

import Foundation
import simd

// The `planar` tracker: the homography of the plane the target lies on, found on each frame by aligning the target's
// template, taken on its own frame, run from that frame forwards and, from it again, backwards over the analysis
// pictures of the frames. Each frame is aligned to the target's own frame, so errors do not build up from frame to
// frame, and the quad reported is the target's corners carried by the homography. Each alignment that meets the
// correlation and the share of inliers is a place the target may lie, and the place taken is the one with the highest
// confidence. Until look-alikes are found, the picture tells the target's place, and an alignment's confidence is
// its share. Once they are, the picture cannot tell the target from them for the rest of the walk, and an alignment's
// confidence is also no more than the frame before's and than 1 − 2d / s, where d is the distance of the centroid it
// puts from the predicted one and s the spacing of the look-alikes, the least distance seen between two of them, so a
// place half that spacing off the prediction holds none and every frame after a place taken off it holds as little.
// The target is lost on the first frame where no alignment meets them, which ends that direction.
struct PlanarTracker: Sendable {
    // MARK: - Property
    static let lostCorrelation = 0.8
    // Inliers are taken against the noise and an edge placed a quarter of a pixel off, and weighed by their share of
    // the variance of the template's values, so the share falls with the share of the target's detail covered, and a
    // wrong alignment, where the detail does not match and only flat parts do, keeps little. At this share the target
    // is lost at about a third covered.
    static let minimumInlierVarianceShare = 0.65
    // The places whose shares lie within `ambiguityMargin` of the largest are look-alikes where two of them lie at
    // other places, such as rows of a list drawn the same. An alignment that puts the target's centroid more than half
    // the target's short side from where another puts it is at another place, and one closer is the same place found
    // less well.
    static let ambiguityMargin = 0.05
    // The places the translation search finds that a frame is aligned from, best first, besides the two guesses. A
    // place whose template correlates with the frame below `lostCorrelation` is not where the target lies, and an
    // alignment from it would only search the frame for a fit it does not hold.
    private static let searchedStartCount = 3

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // MARK: - Private
    // The target on each of `indices` in turn, out to the frame it is lost on. Each frame is aligned from the
    // constant-velocity prediction, the change from the frame before last to the last frame applied once more after
    // the last frame's homography, from the last frame's homography, and from the places the translation search
    // finds around each, and the alignment with the highest confidence is taken.
    private func trackInOrder(
        _ target: Quad,
        in source: any PictureSource,
        from start: Int,
        over indices: [Int]
    ) throws -> [TrackedFrame] {
        let pictures = try source.pictures(atFrames: [start] + indices)
        let first = try pictures.next()
        guard let aligner = TemplateAligner(target: target, on: first) else { return [] }
        let search = TranslationSearch(target: target, on: first)
        let sides = target.corners.indices.map { index in
            let corner = target.corners[index]
            let next = target.corners[(index + 1) % target.corners.count]
            return hypot(next.x - corner.x, next.y - corner.y)
        }
        let distinctDistance = min(sides[0] + sides[2], sides[1] + sides[3]) / 4

        var last = matrix_identity_double3x3
        var beforeLast: simd_double3x3?
        var spacing: Double?
        var confidence = 1.0
        var frames: [TrackedFrame] = []
        for index in indices {
            let pyramid = aligner.pyramid(of: try pictures.next())
            let kept = beforeLast.map { before in last * before.inverse * last }
            let guesses = [kept, last].compactMap { $0 }
            let starts = distinct(
                guesses + (search?.starts(
                    on: pyramid,
                    around: guesses,
                    count: Self.searchedStartCount,
                    minimumScore: Self.lostCorrelation
                ) ?? []),
                of: target,
                within: 1
            )
            let alignments = starts.compactMap { aligner.align(on: pyramid, from: $0) }
            guard
                let found = taken(
                    alignments,
                    of: target,
                    predicted: guesses[0],
                    distinctDistance: distinctDistance,
                    spacing: spacing,
                    confidence: confidence
                ),
                let quad = carried(target, by: found.alignment.homography)
            else {
                break
            }

            frames.append(TrackedFrame(time: source.frameTimes[index], quad: quad, confidence: found.confidence))
            spacing = found.spacing
            confidence = found.confidence
            beforeLast = last
            last = found.alignment.homography
        }

        return frames
    }

    // Of `alignments` that meet the correlation and the share of inliers, the one with the highest confidence, with
    // its confidence and the spacing of the look-alikes known after this frame, where `spacing` is the one known from
    // the frames before and `confidence` the frame before's. Nil where none meets them. An alignment that does not
    // meet the correlation, such as one that took a flat part of the frame with a gain of about 0, can hold any share.
    private func taken(
        _ alignments: [PlaneAlignment],
        of target: Quad,
        predicted prediction: simd_double3x3,
        distinctDistance: Double,
        spacing known: Double?,
        confidence before: Double
    ) -> (alignment: PlaneAlignment, confidence: Double, spacing: Double?)? {
        let places = alignments.compactMap { alignment -> (alignment: PlaneAlignment, centroid: Point)? in
            guard
                alignment.correlation >= Self.lostCorrelation,
                alignment.inlierVarianceShare >= Self.minimumInlierVarianceShare,
                let centroid = carried(target.centroid, by: alignment.homography)
            else {
                return nil
            }

            return (alignment, centroid)
        }
        guard let best = places.max(by: { $0.alignment.inlierVarianceShare < $1.alignment.inlierVarianceShare }) else {
            return nil
        }

        let lookAlikes = places.filter { place in
            place.alignment.inlierVarianceShare > best.alignment.inlierVarianceShare - Self.ambiguityMargin
        }
        let distances = lookAlikes.flatMap { place in lookAlikes.map { distance($0.centroid, place.centroid) } }
        guard let spacing = (distances + [known].compactMap { $0 }).filter({ $0 > distinctDistance }).min() else {
            return (best.alignment, best.alignment.inlierVarianceShare, nil)
        }

        let predicted = carried(target.centroid, by: prediction)
        let scored = places.map { place in
            let motion = predicted.map { 1 - 2 * distance(place.centroid, $0) / spacing } ?? 0
            let confidence = max(0, min(place.alignment.inlierVarianceShare, before, motion))

            return (alignment: place.alignment, confidence: confidence)
        }
        let taken = scored.max { place, other in
            (place.confidence, place.alignment.inlierVarianceShare)
                < (other.confidence, other.alignment.inlierVarianceShare)
        }

        return taken.map { ($0.alignment, $0.confidence, spacing) }
    }

    // `starts` in order without those that put the target's centroid within `radius` media pixels of an earlier
    // one's, which the alignment takes to the same place.
    private func distinct(
        _ starts: [simd_double3x3],
        of target: Quad,
        within radius: Double
    ) -> [simd_double3x3] {
        var kept: [(start: simd_double3x3, centroid: Point)] = []
        for start in starts {
            guard let centroid = carried(target.centroid, by: start) else { continue }
            let isNear = kept.contains { distance($0.centroid, centroid) <= radius }
            if !isNear { kept.append((start, centroid)) }
        }

        return kept.map(\.start)
    }

    private func distance(
        _ point: Point,
        _ other: Point
    ) -> Double {
        hypot(other.x - point.x, other.y - point.y)
    }

    // `point` carried by `homography`, nil where it lies behind its horizon.
    private func carried(
        _ point: Point,
        by homography: simd_double3x3
    ) -> Point? {
        let carried = homography * simd_double3(point.x, point.y, 1)
        guard carried.z > 0 else { return nil }

        return Point(x: carried.x / carried.z, y: carried.y / carried.z)
    }

    // Each corner of `quad` carried by `homography`, nil where one lies behind its horizon.
    private func carried(
        _ quad: Quad,
        by homography: simd_double3x3
    ) -> Quad? {
        let corners = quad.corners.compactMap { carried($0, by: homography) }
        guard corners.count == 4 else { return nil }

        return Quad(topLeft: corners[0], topRight: corners[1], bottomRight: corners[2], bottomLeft: corners[3])
    }
}

extension PlanarTracker: Tracker {
    // MARK: - Lifecycle
    func track(
        _ target: Quad,
        in source: any PictureSource,
        atFrame start: Int,
        over range: ClosedRange<Double>
    ) throws -> [TrackedFrame] {
        let times = source.frameTimes
        let after = times.indices.filter { $0 > start && range.contains(times[$0]) }
        let before = times.indices.filter { $0 < start && range.contains(times[$0]) }.reversed()

        let forward = try trackInOrder(target, in: source, from: start, over: after)
        let backward = try trackInOrder(target, in: source, from: start, over: Array(before))

        return backward.reversed() + [TrackedFrame(time: times[start], quad: target)] + forward
    }
}
