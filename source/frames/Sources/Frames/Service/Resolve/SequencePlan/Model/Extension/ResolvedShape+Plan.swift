//
//  ResolvedShape+Plan.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// A shape clip's entry as resolve planned it, every static property one keyframe at the clip's instant but a carried
// value true on the reference frame, its geometry made from its plan, in the coordinates it is written in.
extension ResolvedShape {
    // MARK: - Property
    // MARK: - Initializer
    init(
        shape: ShapeAppearance,
        geometry found: ClipGeometry,
        instant: Double
    ) {
        self.init(
            kind: shape.kind,
            geometry: ShapeGeometry(plan: shape.geometry, geometry: found, instant: instant),
            radius: shape.radius,
            trim: shape.trim.keyframes(at: instant) { $0 },
            fill: shape.fill,
            stroke: shape.stroke,
            shadow: shape.shadow
        )
    }

    // MARK: - Public
    // MARK: - Private
}
