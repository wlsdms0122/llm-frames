//
//  PropertyValue+Keyframes.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A keyframable property as the keyframe list the resolved document holds: keyframes in time order, those at one
// instant in the order they were written, each with the ease of the span that starts at it. A static value is one
// keyframe at the instant its areas take effect, which holds at every time. A value a motion can carry is a
// `CarriedValue`, a static value true on the reference frame kept as that value.
extension PropertyValue {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // `value` turns each value found into the value the document holds.
    func keyframes<Other: Equatable & Sendable>(
        at instant: Double,
        _ value: (Value) -> Other
    ) -> KeyframeTrack<Other> {
        switch self {
        case let .value(written):
            return KeyframeTrack(Keyframe(at: instant, value: value(written)))

        case let .keyframes(keyframes):
            func read(_ keyframe: PropertyKeyframe<Value>) -> Keyframe<Other> {
                Keyframe(at: keyframe.at, value: value(keyframe.value), ease: keyframe.ease)
            }

            return KeyframeTrack(read(keyframes.first), keyframes.keyframes.dropFirst().map(read))
        }
    }

    func carried<Other: Equatable & Sendable>(
        at instant: Double,
        isOnReferenceFrame: Bool,
        _ value: (Value) -> Other
    ) -> CarriedValue<Other> {
        if isOnReferenceFrame, case let .value(written) = self {
            return .onReferenceFrame(value(written))
        }

        return .keyframes(keyframes(at: instant, value))
    }

    // MARK: - Private
}
