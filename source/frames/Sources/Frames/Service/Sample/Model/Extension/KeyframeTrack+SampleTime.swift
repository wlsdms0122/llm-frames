//
//  KeyframeTrack+SampleTime.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// A track read at a sample time: the value at its instant, clamped to the side of the track's jumps that its
// `frameTime` is on (FRAMES-29).
extension KeyframeTrack {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func value(at time: SampleTime) -> Value where Value: Interpolable {
        value(at: time.instant, onSideOf: time.frameTime)
    }

    func opacity(at time: SampleTime) -> Double where Value == Double {
        opacity(at: time.instant, onSideOf: time.frameTime)
    }

    // MARK: - Private
}
