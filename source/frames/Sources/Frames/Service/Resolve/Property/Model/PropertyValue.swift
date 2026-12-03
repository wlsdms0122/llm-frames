//
//  PropertyValue.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A keyframable property as written: a static value, or keyframes on the clip's clock. A property written both ways
// stopped at the key tables.
enum PropertyValue<Value: Equatable & Sendable>: Equatable, Sendable {
    case value(Value)
    case keyframes(PropertyKeyframeTrack<Value>)

    // MARK: - Property
    // The earliest keyframe, the first written of those at one instant, and nil for a static value.
    var first: PropertyKeyframe<Value>? {
        switch self {
        case .value:
            nil

        case let .keyframes(keyframes):
            keyframes.earliest
        }
    }

    var firstValue: Value {
        switch self {
        case let .value(value):
            value

        case let .keyframes(keyframes):
            keyframes.earliest.value
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    func map<Other: Equatable & Sendable>(_ transform: (Value) throws -> Other) rethrows -> PropertyValue<Other> {
        switch self {
        case let .value(value):
            .value(try transform(value))

        case let .keyframes(keyframes):
            .keyframes(try keyframes.mapValues(transform))
        }
    }

    // MARK: - Private
}
