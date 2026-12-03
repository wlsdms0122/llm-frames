//
//  ShapeGeometryPlan.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// How a shape clip is placed, as planned with its style, keyframes in sequence time: a rect or an ellipse by its box,
// `width` by `height` in output pixels, or by its area, or a path by its vertices, each vertex's point and tangents
// timed apart, joined back to the first when `isClosed`. The area, the vertices and `position`, where the anchor point
// goes, nil where none is written, are in the space the clip's parent gives, output pixels for a clip without one.
// `outset`, timed, is in output pixels and grows the outline the shape draws. `anchor` is the anchor point named on
// the geometry's box, nil for the centre of that box.
enum ShapeGeometryPlan: Equatable, Sendable {
    case box(width: PropertyValue<Double>, height: PropertyValue<Double>, outset: TimedValue)
    case area(PropertyValue<AreaValue>, outset: TimedValue, position: PropertyValue<GeometryPoint>?, anchor: String?)
    case points(
        [PathVertex<CarriedValue<GeometryPoint>, CarriedValue<Point>>],
        isClosed: Bool,
        position: PropertyValue<GeometryPoint>?,
        anchor: String?
    )

    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
