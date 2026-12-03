//
//  CarriedValue+SampleTime.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// A carried value read at a sample time, its keyframes as `KeyframeTrack.value(at:)` reads them.
extension CarriedValue {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func value(at time: SampleTime) -> Value where Value: Interpolable {
        switch self {
        case let .onReferenceFrame(value):
            value

        case let .keyframes(track):
            track.value(at: time)
        }
    }

    // MARK: - Private
}
