//
//  Similarity.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

import Foundation

// The motion on one frame (FRAMES-12 The motion): the similarity M(x) = (s / s₀) R(θ - θ₀) (x - p₀) + p, a translation,
// one uniform scale and one rotation. `transform` is M as a matrix, always of the form `[a, b, -b, a, tx, ty]`, and
// `origin` is p₀, the position on the reference frame, which M takes to the position on the frame.
package struct Similarity: Equatable, Sendable {
    // MARK: - Property
    static let identity = Similarity(transform: .identity, origin: Point(x: 0, y: 0))

    package let transform: AffineTransform
    let origin: Point

    package var scale: Double {
        (transform.a * transform.a + transform.b * transform.b).squareRoot()
    }

    // In degrees, clockwise positive in y-down pixels.
    package var rotation: Double {
        atan2(transform.b, transform.a) * 180 / .pi
    }

    // The translation and the scale without the rotation, as a crop takes them: the origin goes where the motion takes
    // it.
    var upright: Similarity {
        let scale = scale
        let center = transform.apply(to: origin)

        return Similarity(
            transform: AffineTransform(
                a: scale,
                b: 0,
                c: 0,
                d: scale,
                tx: center.x - scale * origin.x,
                ty: center.y - scale * origin.y
            ),
            origin: origin
        )
    }

    // MARK: - Initializer
    init(
        transform: AffineTransform,
        origin: Point
    ) {
        self.transform = transform
        self.origin = origin
    }

    // The motion from the sample on the reference frame to the sample on a frame, with θ in degrees: s cos θ is `a` and
    // s sin θ is `b`, so the reference frame's own sample gives the identity.
    init(
        from reference: ClipMotionSample,
        to sample: ClipMotionSample
    ) {
        let scale = sample.scale / reference.scale
        let angle = (sample.rotation - reference.rotation) * .pi / 180
        let cosine = scale * cos(angle)
        let sine = scale * sin(angle)
        let origin = reference.position
        let center = sample.position

        self.init(
            transform: AffineTransform(
                a: cosine,
                b: sine,
                c: -sine,
                d: cosine,
                tx: center.x - (cosine * origin.x - sine * origin.y),
                ty: center.y - (sine * origin.x + cosine * origin.y)
            ),
            origin: origin
        )
    }

    // MARK: - Public
    func carry(_ point: Point) -> Point {
        transform.apply(to: point)
    }

    // The inverse of the motion: R(-θ) / s about the positions.
    func bringBack(_ point: Point) -> Point {
        let center = transform.apply(to: origin)
        let x = point.x - center.x
        let y = point.y - center.y
        let norm = transform.a * transform.a + transform.b * transform.b

        return Point(
            x: origin.x + (transform.a * x + transform.b * y) / norm,
            y: origin.y + (transform.a * y - transform.b * x) / norm
        )
    }

    // An offset, a path's tangent, is brought back by the inverse's linear part alone, its scale and rotation.
    func bringBack(offset: Point) -> Point {
        let center = transform.apply(to: origin)
        let point = bringBack(Point(x: center.x + offset.x, y: center.y + offset.y))

        return Point(x: point.x - origin.x, y: point.y - origin.y)
    }

    // A rectangle keeps its shape: its centre is carried and its size scaled. A motion that turns turns the space it
    // is carried in, not the rectangle within it.
    func carry(_ rectangle: Rectangle) -> Rectangle {
        Rectangle(center: carry(rectangle.center), width: rectangle.width * scale, height: rectangle.height * scale)
    }

    func bringBack(_ rectangle: Rectangle) -> Rectangle {
        Rectangle(center: bringBack(rectangle.center), width: rectangle.width / scale, height: rectangle.height / scale)
    }

    // MARK: - Private
}
