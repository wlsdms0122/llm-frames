//
//  PropertyKeyframeTrack.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// The keyframes that write one property: at least one, in the order the clip's `keyframes` holds them.
struct PropertyKeyframeTrack<Value: Equatable & Sendable>: Equatable, Sendable {
    // MARK: - Property
    let keyframes: [PropertyKeyframe<Value>]

    // The first keyframe written.
    var first: PropertyKeyframe<Value> {
        keyframes[0]
    }

    // The earliest keyframe, the first written of those at one instant.
    var earliest: PropertyKeyframe<Value> {
        keyframes.dropFirst().reduce(keyframes[0]) { earliest, keyframe in
            keyframe.at < earliest.at ? keyframe : earliest
        }
    }

    // MARK: - Initializer
    init(
        _ first: PropertyKeyframe<Value>,
        _ rest: PropertyKeyframe<Value>...
    ) {
        self.init(first, rest)
    }

    init(
        _ first: PropertyKeyframe<Value>,
        _ rest: [PropertyKeyframe<Value>]
    ) {
        self.keyframes = [first] + rest
    }

    // Nil for no keyframes.
    init?(keyframes: [PropertyKeyframe<Value>]) {
        guard let first = keyframes.first else { return nil }

        self.init(first, Array(keyframes.dropFirst()))
    }

    // MARK: - Public
    func map<Other: Equatable & Sendable>(
        _ transform: (PropertyKeyframe<Value>) throws -> PropertyKeyframe<Other>
    ) rethrows -> PropertyKeyframeTrack<Other> {
        PropertyKeyframeTrack<Other>(try transform(keyframes[0]), try keyframes.dropFirst().map(transform))
    }

    func mapValues<Other: Equatable & Sendable>(
        _ transform: (Value) throws -> Other
    ) rethrows -> PropertyKeyframeTrack<Other> {
        try map { keyframe in keyframe.with(try transform(keyframe.value)) }
    }

    // MARK: - Private
}
