//
//  LeafInterpolation+Value.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// A leaf's track read at a sample time the way the leaf moves between keyframes.
extension LeafInterpolation {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func value(
        of track: KeyframeTrack<LeafValue>,
        at time: SampleTime
    ) -> LeafValue {
        switch self {
        case .linear:
            return track.value(at: time)

        case .geometric:
            return track.mapValues { GeometricLeafValue($0) }.value(at: time).value
        }
    }

    // MARK: - Private
}
