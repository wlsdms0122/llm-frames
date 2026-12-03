//
//  TrackMotion.swift
//  Tracking
//
//  Created by JSilver on 11/16/26.
//

import Foundation

// The similarity, a translation, one uniform scale and one rotation, that takes points nearest by least squares to
// other points in the same order. `transform` is it as a matrix, always of the form `[a, b, -b, a, tx, ty]`.
struct TrackMotion: Equatable, Sendable {
    // MARK: - Property
    let transform: AffineTransform

    var scale: Double {
        (transform.a * transform.a + transform.b * transform.b).squareRoot()
    }

    // In degrees, clockwise positive in y-down pixels.
    var rotation: Double {
        atan2(transform.b, transform.a) * 180 / .pi
    }

    // MARK: - Initializer
    // The least-squares fit of points to points in the same order: with each taken about its centroid, `a` is Σ pᵢ' ·
    // qᵢ', `b` is Σ pᵢ' × qᵢ' and `spread` is Σ |pᵢ'|², so s cos θ = a / spread and s sin θ = b / spread. The same
    // points give the identity exactly.
    init(
        from starts: [Point],
        to ends: [Point]
    ) {
        let origin = Point.centroid(of: starts)
        let center = Point.centroid(of: ends)
        var a = 0.0
        var b = 0.0
        var spread = 0.0
        for (start, end) in zip(starts, ends) {
            let x = start.x - origin.x
            let y = start.y - origin.y
            let endX = end.x - center.x
            let endY = end.y - center.y
            a += x * endX + y * endY
            b += x * endY - y * endX
            spread += x * x + y * y
        }
        let cosine = a / spread
        let sine = b / spread

        self.transform = AffineTransform(
            a: cosine,
            b: sine,
            c: -sine,
            d: cosine,
            tx: center.x - (cosine * origin.x - sine * origin.y),
            ty: center.y - (sine * origin.x + cosine * origin.y)
        )
    }

    // MARK: - Public
    // MARK: - Private
}
