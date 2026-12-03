//
//  NullGeometryPlan.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// How a null clip is placed, as planned, keyframes in sequence time: by its box, `width` by `height` in output pixels,
// or by its area. The area and `position`, where the anchor point goes, nil where none is written, are in the space the
// clip's parent gives, output pixels for a clip without one. `anchor` is the anchor point named on the area, nil for
// its centre.
enum NullGeometryPlan: Equatable, Sendable {
    case box(width: PropertyValue<Double>, height: PropertyValue<Double>)
    case area(PropertyValue<AreaValue>, position: PropertyValue<GeometryPoint>?, anchor: String?)

    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
