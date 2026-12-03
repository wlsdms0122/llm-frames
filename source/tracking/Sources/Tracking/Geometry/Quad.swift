//
//  Quad.swift
//  Tracking
//
//  Created by JSilver on 11/18/26.
//

// A quadrilateral (quad): top left, top right, bottom right and bottom left corners in that order in media pixels, a
// target's corners as it faces on the frame it was found.
struct Quad: Equatable, Sendable {
    // MARK: - Property
    let topLeft: Point
    let topRight: Point
    let bottomRight: Point
    let bottomLeft: Point

    var corners: [Point] {
        [topLeft, topRight, bottomRight, bottomLeft]
    }

    var centroid: Point {
        Point.centroid(of: corners)
    }

    // MARK: - Initializer
    init(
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

    // A rectangle's four corners, as a tracker is given a rectangle.
    init(_ rectangle: Rectangle) {
        self.init(
            topLeft: Point(x: rectangle.x, y: rectangle.y),
            topRight: Point(x: rectangle.x + rectangle.width, y: rectangle.y),
            bottomRight: Point(x: rectangle.x + rectangle.width, y: rectangle.y + rectangle.height),
            bottomLeft: Point(x: rectangle.x, y: rectangle.y + rectangle.height)
        )
    }

    // MARK: - Public
    func applying(_ transform: AffineTransform) -> Quad {
        Quad(
            topLeft: transform.apply(to: topLeft),
            topRight: transform.apply(to: topRight),
            bottomRight: transform.apply(to: bottomRight),
            bottomLeft: transform.apply(to: bottomLeft)
        )
    }

    // MARK: - Private
}
