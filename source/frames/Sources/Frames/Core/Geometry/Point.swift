//
//  Point.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

package struct Point: Interpolable {
    // MARK: - Property
    package let x: Double
    package let y: Double

    // MARK: - Initializer
    package init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    // MARK: - Public
    static func interpolate(
        from start: Point,
        to end: Point,
        progress: Double
    ) -> Point {
        Point(
            x: .interpolate(from: start.x, to: end.x, progress: progress),
            y: .interpolate(from: start.y, to: end.y, progress: progress)
        )
    }

    package static func centroid(of points: [Point]) -> Point {
        let count = Double(points.count)

        return Point(x: points.map(\.x).reduce(0, +) / count, y: points.map(\.y).reduce(0, +) / count)
    }

    // MARK: - Private
}
