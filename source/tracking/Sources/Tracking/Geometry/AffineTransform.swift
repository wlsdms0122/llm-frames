//
//  AffineTransform.swift
//  Tracking
//
//  Created by JSilver on 11/16/26.
//

// The affine matrix `[a, b, c, d, tx, ty]`: a point (x, y) goes to (a x + c y + tx, b x + d y + ty). The y axis points
// down, so a positive angle turns clockwise.
struct AffineTransform: Equatable, Sendable {
    // MARK: - Property
    static let identity = AffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)

    let a: Double
    let b: Double
    let c: Double
    let d: Double
    let tx: Double
    let ty: Double

    // MARK: - Initializer
    init(
        a: Double,
        b: Double,
        c: Double,
        d: Double,
        tx: Double,
        ty: Double
    ) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
        self.tx = tx
        self.ty = ty
    }

    // MARK: - Public
    func apply(to point: Point) -> Point {
        Point(x: a * point.x + c * point.y + tx, y: b * point.x + d * point.y + ty)
    }

    // MARK: - Private
}
