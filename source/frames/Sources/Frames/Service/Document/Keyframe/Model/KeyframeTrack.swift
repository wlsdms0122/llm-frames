//
//  KeyframeTrack.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// The keyframes of one property, in time order, those at one instant in the order written. A track holds at least one.
struct KeyframeTrack<Value: Equatable & Sendable>: Equatable, Sendable {
    // MARK: - Property
    let keyframes: [Keyframe<Value>]

    // The instants the value jumps at, in time order: where a span eased by `step` ends, and where two keyframes meet.
    private var jumps: [Double] {
        zip(keyframes, keyframes.dropFirst())
            .filter { start, end in start.ease == .step || start.at == end.at }
            .map(\.1.at)
    }

    // MARK: - Initializer
    init(
        _ first: Keyframe<Value>,
        _ rest: Keyframe<Value>...
    ) {
        self.init(ordering: [first] + rest)
    }

    init(
        _ first: Keyframe<Value>,
        _ rest: [Keyframe<Value>]
    ) {
        self.init(ordering: [first] + rest)
    }

    // Nil for no keyframe.
    init?(keyframes: [Keyframe<Value>]) {
        guard !keyframes.isEmpty else { return nil }

        self.init(ordering: keyframes)
    }

    private init(ordering keyframes: [Keyframe<Value>]) {
        self.keyframes = keyframes.enumerated()
            .sorted { left, right in
                left.element.at == right.element.at ? left.offset < right.offset : left.element.at < right.element.at
            }
            .map(\.element)
    }

    // MARK: - Public
    // The same track with each keyframe transformed, put in time order again where `transform` moves them.
    func map<Other: Equatable & Sendable>(
        _ transform: (Keyframe<Value>) throws -> Keyframe<Other>
    ) rethrows -> KeyframeTrack<Other> {
        KeyframeTrack<Other>(ordering: try keyframes.map(transform))
    }

    func mapValues<Other: Equatable & Sendable>(_ transform: (Value) throws -> Other) rethrows -> KeyframeTrack<Other> {
        try map { keyframe in Keyframe<Other>(at: keyframe.at, value: try transform(keyframe.value), ease: keyframe.ease) }
    }

    // The keyframes whose value `transform` gives another for, nil where it gives one for none.
    func compactMapValues<Other: Equatable & Sendable>(_ transform: (Value) throws -> Other?) rethrows -> KeyframeTrack<Other>? {
        KeyframeTrack<Other>(keyframes: try keyframes.compactMap { keyframe in
            try transform(keyframe.value).map { Keyframe<Other>(at: keyframe.at, value: $0, ease: keyframe.ease) }
        })
    }

    func value(at time: Double) -> Value where Value: Interpolable {
        let first = keyframes[0]
        let last = keyframes[keyframes.count - 1]
        guard time >= first.at else { return first.value }
        guard time < last.at else { return last.value }

        // The span that holds the time starts at the last keyframe at or before it, so two keyframes at one instant cut.
        guard let index = keyframes.lastIndex(where: { $0.at <= time }) else { return first.value }

        let start = keyframes[index]
        let end = keyframes[index + 1]
        let fraction = (time - start.at) / (end.at - start.at)
        return Value.interpolate(from: start.value, to: end.value, progress: start.ease.value(at: fraction))
    }

    // The value at an instant on T's side, T being the frame's instant: clamped to T's side of every jump between
    // them, and the limit from T's side at that jump (FRAMES-29). A jump is the end of a span eased by `step` and two
    // keyframes at one instant. T reads a jump's later side when it lies on it, so an instant before T is clamped to the
    // value at the jump, and one after T to the value just before it.
    func value(
        at time: Double,
        onSideOf frameTime: Double
    ) -> Value where Value: Interpolable {
        if time > frameTime, let jump = jumps.first(where: { frameTime < $0 && $0 <= time }) {
            return value(justBefore: jump)
        }
        if time < frameTime, let jump = jumps.last(where: { time < $0 && $0 <= frameTime }) {
            return value(at: jump)
        }

        return value(at: time)
    }

    // An ease that overshoots carries an opacity past its keyframes, and an opacity is drawn from 0 to 1.
    func opacity(
        at time: Double,
        onSideOf frameTime: Double
    ) -> Double where Value == Double {
        min(max(value(at: time, onSideOf: frameTime), 0), 1)
    }

    // MARK: - Private
    // The limit from before a jump: a `step` span's start value, or the keyframe the line that reaches it ends on.
    private func value(justBefore jump: Double) -> Value {
        guard let index = keyframes.lastIndex(where: { $0.at < jump }) else { return keyframes[0].value }

        return keyframes[index].ease == .step ? keyframes[index].value : keyframes[index + 1].value
    }
}
