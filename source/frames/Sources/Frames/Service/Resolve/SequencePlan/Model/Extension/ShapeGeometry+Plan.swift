//
//  ShapeGeometry+Plan.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// A shape's geometry plan made its geometry and where it goes, every static property one keyframe at the clip's
// instant. The anchor is named once, as a point of the geometry's box at the instant where evaluation lays that box
// out, the keyframes of a shape with `motion` brought back through its motion to the reference frame, and a path's box
// is the box of its curve (FRAMES-11 Shapes). A geometry that holds a clip area has a box only evaluation knows, so its
// anchor keeps its name and is placed on that box at each instant.
extension ShapeGeometry {
    // MARK: - Property
    // MARK: - Initializer
    init(
        plan: ShapeGeometryPlan,
        geometry found: ClipGeometry,
        instant: Double
    ) {
        let motion = found.motion
        let carried = { (position: PropertyValue<GeometryPoint>?) in
            position?.carried(at: instant, isOnReferenceFrame: found.onReferenceFrame.contains(.position)) { $0 }
        }
        switch plan {
        case let .box(width, height, outset):
            self = .box(
                width: width.keyframes(at: instant) { $0 },
                height: height.keyframes(at: instant) { $0 },
                outset: outset
            )

        case let .area(written, outset, position, anchor):
            let area = written.carried(at: instant, isOnReferenceFrame: found.onReferenceFrame.contains(.area)) { $0.geometry }
            let box = { (motion?.area(area) ?? area).mapValues(\.fixed).value(at: instant) }
            let holdsClipArea = area.values.contains { $0.clipArea != nil }
            self = .area(
                area,
                outset: outset,
                placement: GeometryPlacement(
                    position: carried(position),
                    anchor: anchor.map { Self.anchor(named: $0, holdsClipArea: holdsClipArea, in: box) }
                )
            )

        case let .points(points, isClosed, position, anchor):
            let box = { Self.bounds(of: motion?.vertices(points) ?? points, isClosed: isClosed, at: instant) }
            let holdsClipArea = points.contains { $0.vertex.values.contains { $0.clipArea != nil } }
            self = .points(
                points,
                isClosed: isClosed,
                placement: GeometryPlacement(
                    position: carried(position),
                    anchor: anchor.map { Self.anchor(named: $0, holdsClipArea: holdsClipArea, in: box) }
                )
            )
        }
    }

    // MARK: - Public
    // The box of a path's curve at a time, its points and tangents at that time. A clip area's point takes no part.
    static func bounds(
        of vertices: [PathVertex<CarriedValue<GeometryPoint>, CarriedValue<Point>>],
        isClosed: Bool,
        at time: Double
    ) -> Rectangle {
        let sampled = vertices.map { vertex in
            vertex.map(vertex: { $0.mapValues(\.fixed).value(at: time) }, tangent: { $0.value(at: time) })
        }
        return BezierPath(vertices: sampled, isClosed: isClosed).bounds
    }

    // The anchor point a clip names of its geometry's box: the point itself, or its name where the geometry holds a
    // clip area, whose box only evaluation knows.
    static func anchor(
        named name: String,
        holdsClipArea: Bool,
        in box: () -> Rectangle
    ) -> GeometryAnchor {
        holdsClipArea ? .named(name) : .point(box().point(named: name))
    }

    // MARK: - Private
}
