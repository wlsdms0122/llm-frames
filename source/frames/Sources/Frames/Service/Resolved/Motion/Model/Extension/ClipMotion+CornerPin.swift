//
//  ClipMotion+CornerPin.swift
//  Frames
//
//  Created by JSilver on 11/22/26.
//

// A keyframe of a corner pin with motion brought back to the reference frame (FRAMES-27 A corner pin with motion), as
// resolve checks it and evaluation draws it. Each corner that is a point is brought back through the inverse of the
// homography of the frame shown at its media time, and the keyframe is nil where such a corner does not lie in front
// of that inverse's horizon. A homography the data's quads give has one, and the motion of data without quads has none.
// A corner of a clip area is the named clip's box before its motion, on the reference frame already, and is kept. A
// keyframe of points only is also nil where its corner pin brought back is not strictly convex; one holding a clip area
// is tested where it draws, since only evaluation knows the named clip's box.
extension ClipMotion {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func broughtBack(
        _ cornerPin: GeometryQuad,
        atMediaTime time: Double
    ) -> GeometryQuad? {
        let sample = sample(atMediaTime: time)
        guard let homography = homography(on: sample) else { return nil }

        let inverse = homography.inverse
        let corners = cornerPin.corners.compactMap { corner -> GeometryPoint? in
            guard case let .point(point) = corner else { return corner }
            guard let quad = sample.quad else { return inverse.apply(to: point).map(GeometryPoint.point) }

            return inverse.apply(to: point, inFrontOf: quad).map(GeometryPoint.point)
        }
        guard corners.count == 4 else { return nil }

        let broughtBack = GeometryQuad(corners: corners)
        if let quad = broughtBack.fixed, !quad.isStrictlyConvex {
            return nil
        }

        return broughtBack
    }

    // MARK: - Private
}
