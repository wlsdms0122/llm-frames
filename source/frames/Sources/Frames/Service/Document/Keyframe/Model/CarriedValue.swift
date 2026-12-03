//
//  CarriedValue.swift
//  Frames
//
//  Created by JSilver on 11/21/26.
//

// A carried value of a clip's geometry as resolve gives it (FRAMES-19 Timed values): keyframes in sequence time, or a
// static value of a clip with `motion` true on the reference frame (FRAMES-12 The motion). A static value holds at
// every time, and the motion does not bring it back, since it is the identity on that frame. A static value of a clip
// without `motion` is one keyframe at the clip's instant.
enum CarriedValue<Value: Equatable & Sendable>: Equatable, Sendable {
    case onReferenceFrame(Value)
    case keyframes(KeyframeTrack<Value>)

    // MARK: - Property
    // Every value written: the static value, or each keyframe's in the order written.
    var values: [Value] {
        switch self {
        case let .onReferenceFrame(value):
            [value]

        case let .keyframes(track):
            track.keyframes.map(\.value)
        }
    }

    // The time of each keyframe, none for a static value.
    var keyframeTimes: [Double] {
        switch self {
        case .onReferenceFrame:
            []

        case let .keyframes(track):
            track.keyframes.map(\.at)
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    func value(at time: Double) -> Value where Value: Interpolable {
        switch self {
        case let .onReferenceFrame(value):
            value

        case let .keyframes(track):
            track.value(at: time)
        }
    }

    // The same value with each value transformed alike, at whatever time it holds.
    func mapValues<Other: Equatable & Sendable>(_ transform: (Value) throws -> Other) rethrows -> CarriedValue<Other> {
        try carried(keyframe: { value, _ in try transform(value) }, onReferenceFrame: transform)
    }

    // The same value with each keyframe transformed at its own time, and a static value by `onReferenceFrame`.
    func carried<Other: Equatable & Sendable>(
        keyframe transform: (Value, Double) throws -> Other,
        onReferenceFrame: (Value) throws -> Other
    ) rethrows -> CarriedValue<Other> {
        switch self {
        case let .onReferenceFrame(value):
            .onReferenceFrame(try onReferenceFrame(value))

        case let .keyframes(track):
            .keyframes(try track.map { Keyframe(at: $0.at, value: try transform($0.value, $0.at), ease: $0.ease) })
        }
    }

    // MARK: - Private
}
