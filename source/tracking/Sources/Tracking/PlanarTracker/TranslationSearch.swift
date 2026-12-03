//
//  TranslationSearch.swift
//  Tracking
//
//  Created by JSilver on 12/2/26.
//

import Foundation
import simd

// Finds where on a frame the target may lie, for the alignment to start from: the template's pixels carried by a
// guess and moved by a translation, scored by the zero-mean normalised cross-correlation of the template's values
// with the frame's there, coarse to fine over the pyramid. On the coarsest level, the one on which the target's short
// side keeps `minimumSide` pixels, up to `maximumLevel`, every translation within `reach` media pixels of each guess
// is tried, and the `hypothesisCount` highest local maxima are kept. Each is then moved to the best of the nine
// translations about it on every finer level, so a place that looks like the target on the coarse level, such as the
// next row of a list, is kept until the finest level tells the two apart. The places are given best first by their
// score on the finest level.
struct TranslationSearch: Sendable {
    // MARK: - Property
    static let reach = 128.0

    private static let minimumSide = 8.0
    private static let maximumLevel = 5
    private static let maximumCount = 2000
    private static let hypothesisCount = 8

    // The coarsest level searched.
    private let level: Int
    // One for each level, from 0.
    private let templates: [PlaneTemplate]
    // From the templates' normalised coordinates to media pixels.
    private let normalisation: simd_double3x3

    // MARK: - Initializer
    // Nil when a level's template holds fewer than 8 pixels.
    init?(
        target: Quad,
        on image: GreyImage
    ) {
        let corners = target.corners.map { CGPoint(x: $0.x, y: $0.y) }
        let sides = corners.indices.map { index in
            let next = corners[(index + 1) % corners.count]
            return hypot(next.x - corners[index].x, next.y - corners[index].y)
        }
        let short = min((sides[0] + sides[2]) / 2, (sides[1] + sides[3]) / 2)
        let scale = sides.reduce(0, +) / 8
        let centroid = CGPoint(x: target.centroid.x, y: target.centroid.y)
        var level = 0
        while level < Self.maximumLevel, short / pow(2, Double(level + 1)) >= Self.minimumSide {
            level += 1
        }

        let templates = image.smoothed().pyramid(levels: level).enumerated().map { level, image in
            let factor = pow(2, Double(level))
            return PlaneTemplate(
                image: image,
                quad: corners.map { CGPoint(x: $0.x / factor, y: $0.y / factor) },
                centroid: CGPoint(x: centroid.x / factor, y: centroid.y / factor),
                scale: scale / factor,
                maximumCount: Self.maximumCount
            )
        }
        guard templates.allSatisfy({ $0.count >= 8 }) else { return nil }

        self.level = level
        self.templates = templates
        self.normalisation = simd_double3x3(rows: [
            simd_double3(scale, 0, centroid.x),
            simd_double3(0, scale, centroid.y),
            simd_double3(0, 0, 1)
        ])
    }

    // MARK: - Public
    // The places found around `guesses` on a frame whose levels from 0 are `pyramid` that score at least
    // `minimumScore` on the finest level, as the guesses moved by translations, best first, at most `count`. The
    // levels past the last of `pyramid` are made by halving it.
    func starts(
        on pyramid: [GreyImage],
        around guesses: [simd_double3x3],
        count: Int,
        minimumScore: Double
    ) -> [simd_double3x3] {
        var images = pyramid
        while images.count <= level {
            images.append(images[images.count - 1].halved())
        }

        var hypotheses = guesses.flatMap { guess in
            peaks(on: images[level], around: guess).map { (guess: guess, offset: $0.offset, score: $0.score) }
        }
        for level in stride(from: level - 1, through: 0, by: -1) {
            hypotheses = hypotheses.compactMap { hypothesis in
                let bases = self.bases(of: hypothesis.guess, on: level)
                let around = (x: 2 * hypothesis.offset.x, y: 2 * hypothesis.offset.y)
                let scored = (-1...1).flatMap { dy in (-1...1).map { dx in (x: around.x + dx, y: around.y + dy) } }
                    .compactMap { offset in
                        score(on: images[level], of: templates[level], bases: bases, offset: offset)
                            .map { (offset: offset, score: $0) }
                    }
                guard let best = scored.max(by: { $0.score < $1.score }) else { return nil }

                return (hypothesis.guess, best.offset, best.score)
            }
        }

        var places: [simd_double2] = []
        var starts: [simd_double3x3] = []
        for hypothesis in hypotheses.sorted(by: { $0.score > $1.score }) {
            guard hypothesis.score >= minimumScore else { break }

            let start = translated(hypothesis.guess, by: hypothesis.offset)
            let carried = start * normalisation[2]
            let place = simd_double2(carried.x / carried.z, carried.y / carried.z)
            guard !places.contains(where: { simd_distance($0, place) < 1 }) else { continue }

            places.append(place)
            starts.append(start)
            if starts.count == count { break }
        }

        return starts
    }

    // MARK: - Private
    // The highest local maxima of the score over every translation within `reach` of `guess` on the coarsest level,
    // in that level's pixels.
    private func peaks(
        on image: GreyImage,
        around guess: simd_double3x3
    ) -> [(offset: (x: Int, y: Int), score: Double)] {
        let reach = Int((Self.reach / pow(2, Double(level))).rounded(.up))
        let side = 2 * reach + 1
        let bases = self.bases(of: guess, on: level)
        var scores = [Double](repeating: -.infinity, count: side * side)
        for y in -reach...reach {
            for x in -reach...reach {
                if let score = score(on: image, of: templates[level], bases: bases, offset: (x, y)) {
                    scores[(y + reach) * side + x + reach] = score
                }
            }
        }

        let maxima = scores.indices.filter { index in
            let score = scores[index]
            guard score.isFinite else { return false }

            let column = index % side
            let row = index / side
            for dy in -1...1 {
                for dx in -1...1 where dx != 0 || dy != 0 {
                    let x = column + dx
                    let y = row + dy
                    guard x >= 0, x < side, y >= 0, y < side else { continue }
                    let neighbour = scores[y * side + x]
                    if neighbour > score || (neighbour == score && y * side + x < index) { return false }
                }
            }

            return true
        }

        return maxima.sorted { scores[$0] > scores[$1] }.prefix(Self.hypothesisCount).map { index in
            ((index % side - reach, index / side - reach), scores[index])
        }
    }

    // Where each pixel of the template of `level` lies on that level of the frame under `guess`, less half a pixel,
    // so the pixel whose centre it lies past is its whole part.
    private func bases(
        of guess: simd_double3x3,
        on level: Int
    ) -> [(x: Double, y: Double)] {
        let factor = pow(2, Double(level))
        let template = templates[level]

        return zip(template.xs, template.ys).map { x, y in
            let carried = guess * normalisation * simd_double3(x, y, 1)
            return (x: carried.x / carried.z / factor - 0.5, y: carried.y / carried.z / factor - 0.5)
        }
    }

    // `guess` moved by `offset` pixels of level 0, which are media pixels.
    private func translated(
        _ guess: simd_double3x3,
        by offset: (x: Int, y: Int)
    ) -> simd_double3x3 {
        let translation = simd_double3x3(rows: [
            simd_double3(1, 0, Double(offset.x)),
            simd_double3(0, 1, Double(offset.y)),
            simd_double3(0, 0, 1)
        ])

        return translation * guess
    }

    // The correlation of `template` with `image` at its pixels' `bases` moved by `offset`, read by bilinear
    // interpolation, over the pixels whose four neighbours lie in the image. Nil where fewer than half the template's
    // pixels do, or where either side is of one value.
    private func score(
        on image: GreyImage,
        of template: PlaneTemplate,
        bases: [(x: Double, y: Double)],
        offset: (x: Int, y: Int)
    ) -> Double? {
        let templateValues = template.values
        var count = 0
        var sum = 0.0
        var square = 0.0
        var templateSum = 0.0
        var templateSquare = 0.0
        var product = 0.0
        image.values.withUnsafeBufferPointer { values in
            for index in bases.indices {
                let x = bases[index].x + Double(offset.x)
                let y = bases[index].y + Double(offset.y)
                let column = Int(x.rounded(.down))
                let row = Int(y.rounded(.down))
                guard column >= 0, row >= 0, column + 1 < image.width, row + 1 < image.height else { continue }

                let rightward = Float(x - Double(column))
                let downward = Float(y - Double(row))
                let top = row * image.width + column
                let bottom = top + image.width
                let upper = values[top] * (1 - rightward) + values[top + 1] * rightward
                let lower = values[bottom] * (1 - rightward) + values[bottom + 1] * rightward
                let value = Double(upper * (1 - downward) + lower * downward)
                guard !value.isNaN else { continue }

                let templateValue = templateValues[index]
                count += 1
                sum += value
                square += value * value
                templateSum += templateValue
                templateSquare += templateValue * templateValue
                product += value * templateValue
            }
        }
        guard count * 2 >= template.count else { return nil }

        let total = Double(count)
        let covariance = product - sum * templateSum / total
        let variance = square - sum * sum / total
        let templateVariance = templateSquare - templateSum * templateSum / total
        guard variance > 0, templateVariance > 0 else { return nil }

        return covariance / (variance * templateVariance).squareRoot()
    }
}
