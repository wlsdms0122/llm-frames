//
//  Quad.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// A quadrilateral (quad): top left, top right, bottom right and bottom left corners in that order (FRAMES-21). A quad
// of motion data is in media pixels of the motion's media, the moving thing's corners as it faces on its frame.
package struct Quad: Equatable, Sendable {
    // MARK: - Property
    package let topLeft: Point
    package let topRight: Point
    package let bottomRight: Point
    package let bottomLeft: Point

    package var corners: [Point] {
        [topLeft, topRight, bottomRight, bottomLeft]
    }

    package var centroid: Point {
        Point.centroid(of: corners)
    }

    // The four turns z_k = (x_{k+1} - x_k) (y_{k+2} - y_{k+1}) - (y_{k+1} - y_k) (x_{k+2} - x_{k+1}), k = 0 to 3 with
    // indices taken modulo 4 (FRAMES-27). Each product is rounded before the subtraction, with no fused multiply-add, so
    // the test decides alike in every implementation for points written in the document.
    var turns: [Double] {
        let corners = corners

        return (0 ..< 4).map { index in
            let first = corners[index]
            let second = corners[(index + 1) % 4]
            let third = corners[(index + 2) % 4]
            let product = (second.x - first.x) * (third.y - second.y)
            let other = (second.y - first.y) * (third.x - second.x)

            return product - other
        }
    }

    // The sign the four turns share, nil when they do not share one: a turn of 0 is neither above nor below 0, so a
    // quad with three corners on one line or two on one point has none.
    package var orientation: Orientation? {
        let turns = turns
        if turns.allSatisfy({ $0 > 0 }) {
            return .clockwise
        }
        if turns.allSatisfy({ $0 < 0 }) {
            return .counterclockwise
        }

        return nil
    }

    package var isStrictlyConvex: Bool {
        orientation != nil
    }

    // MARK: - Initializer
    package init(
        topLeft: Point,
        topRight: Point,
        bottomRight: Point,
        bottomLeft: Point
    ) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    // A rectangle's four corners.
    package init(_ rectangle: Rectangle) {
        self.init(
            topLeft: Point(x: rectangle.x, y: rectangle.y),
            topRight: Point(x: rectangle.x + rectangle.width, y: rectangle.y),
            bottomRight: Point(x: rectangle.x + rectangle.width, y: rectangle.y + rectangle.height),
            bottomLeft: Point(x: rectangle.x, y: rectangle.y + rectangle.height)
        )
    }

    // MARK: - Public
    package func applying(_ transform: AffineTransform) -> Quad {
        Quad(
            topLeft: transform.apply(to: topLeft),
            topRight: transform.apply(to: topRight),
            bottomRight: transform.apply(to: bottomRight),
            bottomLeft: transform.apply(to: bottomLeft)
        )
    }

    // MARK: - Private
}
