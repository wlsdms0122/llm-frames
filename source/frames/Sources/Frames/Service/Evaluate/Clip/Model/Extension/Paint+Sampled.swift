//
//  Paint+Sampled.swift
//  Frames
//
//  Created by JSilver on 11/19/26.
//

// A shape's paint at one instant, from a sampled `fill` or stroke `paint` form, nil where it is off. A gradient's
// points are fractions of the shape's box as it is placed at that instant, `[x + u × w, y + v × h]`, and a radial
// radius that is a number is a fraction of the distance from its centre to the box's farthest corner, and one that is
// a pair `[rx, ry]` the semi-axes `rx × √2 × W` and `ry × √2 × H`, W and H the distances from its centre to the
// farther of the box's left and right edges and of its top and bottom edges, so the gradient follows the box. Each
// sampled offset, already clamped to 0 to 1, is raised to the one before it.
extension Paint {
    // MARK: - Property
    // MARK: - Initializer
    init?(
        sampled: SampledValue?,
        box: Rectangle
    ) {
        guard case let .form(name, body) = sampled else { return nil }

        let point = { (key: String) -> Point? in
            body[key]?.numbers.map { fractions in
                Point(x: box.x + fractions[0] * box.width, y: box.y + fractions[1] * box.height)
            }
        }
        let shape: GradientShape
        switch name {
        case ValueStructure.colorForm:
            guard let color = body.color else { return nil }

            self = .color(color)
            return

        case "kind:linear":
            guard let from = point("from"), let to = point("to") else { return nil }

            shape = .linear(from: from, to: to)

        case "kind:radial":
            guard let center = point("center") else { return nil }

            shape = .radial(center: center, radius: Self.radius(body["radius"], about: center, in: box))

        default:
            return nil
        }

        guard case let .list(elements) = body["stops"] else { return nil }

        var least = 0.0
        let stops = elements.compactMap { element -> GradientStop? in
            guard
                case let .list(pair) = element,
                pair.count == 2,
                let offset = pair[0].number,
                let color = pair[1].color
            else { return nil }

            least = max(least, offset)
            return GradientStop(offset: least, color: color)
        }
        self = .gradient(Gradient(shape: shape, stops: stops))
    }

    // MARK: - Public
    // MARK: - Private
    private static func radius(
        _ sampled: SampledValue?,
        about center: Point,
        in box: Rectangle
    ) -> GradientRadius {
        let across = max(center.x - box.x, box.maxX - center.x)
        let down = max(center.y - box.y, box.maxY - center.y)
        if let fractions = sampled?.numbers, fractions.count == 2 {
            return .ellipse(x: fractions[0] * 2.0.squareRoot() * across, y: fractions[1] * 2.0.squareRoot() * down)
        }

        return .circle((sampled?.number ?? 1) * (across * across + down * down).squareRoot())
    }
}
