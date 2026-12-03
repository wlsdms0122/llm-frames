//
//  ResolvedMask+Samples.swift
//  FramesTests
//
//  Created by JSilver on 11/19/26.
//

@testable import Frames

// A mask whose every number is keyed at the same times, given by its geometry and feather at each, all of one form as
// the first's: one sample for a mask no keyframe moves.
extension ResolvedMask {
    // MARK: - Property
    // MARK: - Initializer
    init(
        geometry: PathGeometry,
        feather: Double,
        isInverted: Bool,
        mode: MaskMode,
        at time: Double = 0
    ) {
        self.init(samples: [(time, geometry, feather)], isInverted: isInverted, mode: mode)
    }

    init(
        samples: [(at: Double, geometry: PathGeometry, feather: Double)],
        isInverted: Bool = false,
        mode: MaskMode = .add
    ) {
        func track<Value: Equatable & Sendable>(
            _ value: ((at: Double, geometry: PathGeometry, feather: Double)) -> Value
        ) -> KeyframeTrack<Value> {
            let keyframes = samples.map { Keyframe(at: $0.at, value: value($0)) }

            return KeyframeTrack(keyframes[0], Array(keyframes.dropFirst()))
        }
        let areas = track { sample -> GeometryArea in
            switch sample.geometry {
            case let .rect(rectangle, _), let .ellipse(rectangle):
                .rectangle(rectangle)

            case .path:
                .rectangle(Rectangle(x: 0, y: 0, width: 0, height: 0))
            }
        }

        let geometry: ResolvedMaskGeometry = switch samples[0].geometry {
        case .rect:
            .rect(.area(.keyframes(areas)), radius: .keyframes(track { sample -> CornerRadii in
                if case let .rect(_, radius) = sample.geometry { radius } else { 0 }
            }))

        case .ellipse:
            .ellipse(.area(.keyframes(areas)))

        case let .path(path):
            .path(path.vertices.indices.map { index in
                let leaf = { (value: @escaping (PathVertex<Point, Point>) -> Point) in
                    track { sample -> Point in
                        if case let .path(sampled) = sample.geometry { value(sampled.vertices[index]) } else { Point(x: 0, y: 0) }
                    }
                }
                return PathVertex(
                    vertex: .keyframes(leaf(\.vertex).mapValues(GeometryPoint.point)),
                    inTangent: .keyframes(leaf(\.inTangent)),
                    outTangent: .keyframes(leaf(\.outTangent))
                )
            })
        }

        self.init(
            geometry: geometry,
            feather: track(\.feather),
            isInverted: isInverted,
            mode: mode
        )
    }

    // MARK: - Public
    // MARK: - Private
}
