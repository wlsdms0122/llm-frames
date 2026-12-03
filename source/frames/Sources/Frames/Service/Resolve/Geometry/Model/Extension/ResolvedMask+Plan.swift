//
//  ResolvedMask+Plan.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// A mask as resolve times it, from the timed value of one mask the key tables and timing have checked: its `kind`
// names its geometry, given by `area`, by the box `width`, `height` and `position`, or by `points`, and a path is
// closed, each vertex's point and tangents timed apart. An area or a point the planner kept as a clip area stays one.
extension ResolvedMask {
    // MARK: - Property
    // MARK: - Initializer
    init?(timed: TimedValue) {
        guard
            let shape = Self.fixed(timed["kind"])?.stringValue.flatMap(ShapeKind.init(rawValue:)),
            let mode = Self.fixed(timed["mode"])?.stringValue.flatMap(MaskMode.init(rawValue:)),
            let isInverted = Self.fixed(timed["invert"])?.boolValue,
            let feather = Self.numbers(timed["feather"])
        else {
            return nil
        }

        let geometry: ResolvedMaskGeometry
        if shape == .path {
            guard case let .list(elements) = timed["points"] else { return nil }

            geometry = .path(elements.compactMap { vertex in
                guard
                    let point = Self.points(vertex["vertex"]),
                    let inTangent = Self.points(vertex["inTangent"]),
                    let outTangent = Self.points(vertex["outTangent"])
                else {
                    return nil
                }

                return PathVertex(
                    vertex: .keyframes(point),
                    inTangent: .keyframes(inTangent.mapValues(\.fixed)),
                    outTangent: .keyframes(outTangent.mapValues(\.fixed))
                )
            })
        } else {
            guard let rectangle = Self.rectangle(of: timed) else { return nil }

            if shape == .rect, let radius = Self.corners(timed["radius"]) {
                geometry = .rect(rectangle, radius: .keyframes(radius))
            } else {
                geometry = .ellipse(rectangle)
            }
        }

        self.init(geometry: geometry, feather: feather, isInverted: isInverted, mode: mode)
    }

    // MARK: - Public
    // MARK: - Private
    private static func rectangle(of timed: TimedValue) -> ResolvedMaskRectangle? {
        if let written = track(timed["area"]) {
            let area = written.compactMapValues { leaf -> GeometryArea? in
                switch leaf {
                case let .numbers(numbers) where numbers.count == 4:
                    .rectangle(Rectangle(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3]))

                case let .area(clip):
                    .clip(clip)

                default:
                    nil
                }
            }

            return area.map { .area(.keyframes($0)) }
        }
        guard
            let width = numbers(timed["width"]),
            let height = numbers(timed["height"]),
            let position = points(timed["position"])
        else {
            return nil
        }

        return .box(width: .keyframes(width), height: .keyframes(height), position: .keyframes(position))
    }

    private static func fixed(_ value: TimedValue?) -> JSONValue? {
        guard case let .fixed(json) = value else { return nil }

        return json
    }

    private static func track(_ value: TimedValue?) -> KeyframeTrack<LeafValue>? {
        guard case let .track(keyframes) = value else { return nil }

        return keyframes
    }

    private static func numbers(_ value: TimedValue?) -> KeyframeTrack<Double>? {
        track(value)?.compactMapValues { leaf in
            guard case let .number(number) = leaf else { return nil }

            return number
        }
    }

    private static func corners(_ value: TimedValue?) -> KeyframeTrack<CornerRadii>? {
        track(value)?.compactMapValues { leaf in
            guard case let .numbers(numbers) = leaf else { return nil }

            return CornerRadii(values: numbers)
        }
    }

    private static func points(_ value: TimedValue?) -> KeyframeTrack<GeometryPoint>? {
        track(value)?.compactMapValues { leaf -> GeometryPoint? in
            switch leaf {
            case let .numbers(numbers) where numbers.count == 2:
                .point(Point(x: numbers[0], y: numbers[1]))

            case let .point(clip, name):
                .clip(clip, point: name)

            default:
                nil
            }
        }
    }
}
