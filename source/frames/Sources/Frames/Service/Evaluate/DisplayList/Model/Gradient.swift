//
//  Gradient.swift
//  Frames
//
//  Created by JSilver on 11/19/26.
//

// A linear or a radial gradient in an item's own coordinates, carried by its transform with its geometry, its stops'
// offsets from 0 to 1 and in order.
package struct Gradient: Equatable, Sendable {
    // MARK: - Property
    package let shape: GradientShape
    package let stops: [GradientStop]

    // A linear gradient whose ends are one point, or a radial one of radius 0 or with a semi-axis of 0, paints its last
    // stop's colour.
    package var isDegenerate: Bool {
        switch shape {
        case let .linear(from, to):
            from == to

        case let .radial(_, .circle(radius)):
            radius <= 0

        case let .radial(_, .ellipse(x, y)):
            x <= 0 || y <= 0
        }
    }

    // MARK: - Initializer
    package init(
        shape: GradientShape,
        stops: [GradientStop]
    ) {
        self.shape = shape
        self.stops = stops
    }

    // MARK: - Public
    // The gradient's position at a point: its projection onto the line from `from` to `to` in lengths of that line,
    // its distance from the centre in radii, or for an ellipse the square root of the sum of the squares of its offsets
    // from the centre along each axis in that axis's semi-axes. Nil where the gradient is degenerate.
    package func position(of point: Point) -> Double? {
        guard !isDegenerate else { return nil }

        switch shape {
        case let .linear(from, to):
            let axis = Point(x: to.x - from.x, y: to.y - from.y)
            return ((point.x - from.x) * axis.x + (point.y - from.y) * axis.y) / (axis.x * axis.x + axis.y * axis.y)

        case let .radial(center, .circle(radius)):
            return ((point.x - center.x) * (point.x - center.x) + (point.y - center.y) * (point.y - center.y))
                .squareRoot() / radius

        case let .radial(center, .ellipse(x, y)):
            let across = (point.x - center.x) / x
            let down = (point.y - center.y) / y
            return (across * across + down * down).squareRoot()
        }
    }

    // Straight red, green, blue and alpha of the encoded form at a position: the first stop's at or below its offset,
    // the last stop's at or past its offset, and between two neighbouring stops their colours interpolated on the
    // encoded form with premultiplied alpha, so a transparent stop adds no colour of its own. Where two stops share an
    // offset the later one's colour starts there.
    package func channels(at position: Double) -> [Double] {
        guard let first = stops.first, let last = stops.last else { return [0, 0, 0, 0] }
        guard position > first.offset else { return Self.channels(of: first.color) }
        guard let index = stops.indices.dropFirst().first(where: { position < stops[$0].offset }) else {
            return Self.channels(of: last.color)
        }

        let lower = stops[index - 1]
        let upper = stops[index]
        let progress = (position - lower.offset) / (upper.offset - lower.offset)
        let mixed = zip(lower.color.premultiplied, upper.color.premultiplied)
            .map { start, end in start + (end - start) * progress }

        return Self.channels(of: Color(premultiplied: mixed))
    }

    // MARK: - Private
    private static func channels(of color: Color) -> [Double] {
        [color.red, color.green, color.blue, color.alpha]
    }
}
