//
//  Keyframe.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

struct Keyframe<Value: Equatable & Sendable>: Equatable, Sendable {
    // MARK: - Property
    let at: Double
    let value: Value
    let ease: Ease

    // MARK: - Initializer
    init(
        at: Double,
        value: Value,
        ease: Ease = .linear
    ) {
        self.at = at
        self.value = value
        self.ease = ease
    }

    // MARK: - Public
    func map<Other: Equatable & Sendable>(_ transform: (Value) -> Other) -> Keyframe<Other> {
        Keyframe<Other>(at: at, value: transform(value), ease: ease)
    }

    // MARK: - Private
}
