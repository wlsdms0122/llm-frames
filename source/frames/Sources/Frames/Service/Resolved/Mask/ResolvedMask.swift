//
//  ResolvedMask.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// One mask of a clip: its geometry in the clip's own coordinate space and its feather in output pixels, each number
// a keyframe list in sequence time, and whether it is inverted and how it combines with the masks before it, which
// are static.
struct ResolvedMask: Equatable, Sendable {
    // MARK: - Property
    let geometry: ResolvedMaskGeometry
    let feather: KeyframeTrack<Double>
    let isInverted: Bool
    let mode: MaskMode

    // MARK: - Initializer
    init(
        geometry: ResolvedMaskGeometry,
        feather: KeyframeTrack<Double>,
        isInverted: Bool,
        mode: MaskMode
    ) {
        self.geometry = geometry
        self.feather = feather
        self.isInverted = isInverted
        self.mode = mode
    }

    // MARK: - Public
    // A feather sampled below 0 by an ease that overshoots is 0.
    func sampled(at time: SampleTime) -> MaskSample {
        MaskSample(
            geometry: geometry.sampled(at: time),
            feather: max(feather.value(at: time), 0),
            isInverted: isInverted,
            mode: mode
        )
    }

    // The same mask with each keyframe of its geometry carried to another space at its own time: an area, a box's
    // centre and each vertex's point by `area` and `point`, each tangent, an offset, by `tangent`, and a box's size
    // and a rect's corner radii by the factor `scale` gives.
    // The time is nil for a static value true on the reference frame. A clip area is in the space the clip is drawn in,
    // so it stays, and the feather is in output pixels and stays.
    func carried(
        area: (Rectangle, Double?, MaskLeaf) throws -> Rectangle,
        point: (Point, Double?, MaskLeaf) throws -> Point,
        tangent: (Point, Double?) throws -> Point,
        scale: (Double?) throws -> Double
    ) rethrows -> ResolvedMask {
        let geometry: ResolvedMaskGeometry = switch self.geometry {
        case let .rect(box, radius):
            .rect(
                try Self.carried(box, area: area, point: point, scale: scale),
                radius: try Self.carried(radius) { try $0.scaled(by: scale($1)) }
            )

        case let .ellipse(box):
            .ellipse(try Self.carried(box, area: area, point: point, scale: scale))

        case let .path(vertices):
            .path(try vertices.enumerated().map { index, vertex in
                PathVertex(
                    vertex: try Self.carried(vertex.vertex) { value, time in
                        try value.map { try point($0, time, .point(index)) }
                    },
                    inTangent: try Self.carried(vertex.inTangent, by: tangent),
                    outTangent: try Self.carried(vertex.outTangent, by: tangent)
                )
            })
        }

        return ResolvedMask(geometry: geometry, feather: feather, isInverted: isInverted, mode: mode)
    }

    // The same mask with each leaf of its geometry that `isOnReferenceFrame` takes a static value true on the reference frame.
    func onReferenceFrame(where isOnReferenceFrame: (MaskLeaf) -> Bool) -> ResolvedMask {
        let geometry: ResolvedMaskGeometry = switch self.geometry {
        case let .rect(box, radius):
            .rect(Self.onReferenceFrame(box, where: isOnReferenceFrame), radius: Self.onReferenceFrame(radius, isOnReferenceFrame(.radius)))

        case let .ellipse(box):
            .ellipse(Self.onReferenceFrame(box, where: isOnReferenceFrame))

        case let .path(vertices):
            .path(vertices.enumerated().map { index, vertex in
                PathVertex(
                    vertex: Self.onReferenceFrame(vertex.vertex, isOnReferenceFrame(.point(index))),
                    inTangent: Self.onReferenceFrame(vertex.inTangent, isOnReferenceFrame(.inTangent(index))),
                    outTangent: Self.onReferenceFrame(vertex.outTangent, isOnReferenceFrame(.outTangent(index)))
                )
            })
        }

        return ResolvedMask(geometry: geometry, feather: feather, isInverted: isInverted, mode: mode)
    }

    // MARK: - Private
    private static func onReferenceFrame(
        _ rectangle: ResolvedMaskRectangle,
        where isOnReferenceFrame: (MaskLeaf) -> Bool
    ) -> ResolvedMaskRectangle {
        switch rectangle {
        case let .area(area):
            .area(onReferenceFrame(area, isOnReferenceFrame(.area)))

        case let .box(width, height, position):
            .box(
                width: onReferenceFrame(width, isOnReferenceFrame(.width)),
                height: onReferenceFrame(height, isOnReferenceFrame(.height)),
                position: onReferenceFrame(position, isOnReferenceFrame(.position))
            )
        }
    }

    private static func onReferenceFrame<Value>(
        _ value: CarriedValue<Value>,
        _ isOnReferenceFrame: Bool
    ) -> CarriedValue<Value> {
        guard isOnReferenceFrame, case let .keyframes(track) = value, track.keyframes.count == 1 else { return value }

        return .onReferenceFrame(track.keyframes[0].value)
    }

    private static func carried(
        _ rectangle: ResolvedMaskRectangle,
        area: (Rectangle, Double?, MaskLeaf) throws -> Rectangle,
        point: (Point, Double?, MaskLeaf) throws -> Point,
        scale: (Double?) throws -> Double
    ) rethrows -> ResolvedMaskRectangle {
        switch rectangle {
        case let .area(keyframes):
            .area(try carried(keyframes) { value, time in try value.map { try area($0, time, .area) } })

        case let .box(width, height, position):
            .box(
                width: try carried(width) { try $0 * scale($1) },
                height: try carried(height) { try $0 * scale($1) },
                position: try carried(position) { value, time in try value.map { try point($0, time, .position) } }
            )
        }
    }

    private static func carried<Value>(
        _ value: CarriedValue<Value>,
        by carry: (Value, Double?) throws -> Value
    ) rethrows -> CarriedValue<Value> {
        try value.carried(keyframe: { try carry($0, $1) }, onReferenceFrame: { try carry($0, nil) })
    }
}
