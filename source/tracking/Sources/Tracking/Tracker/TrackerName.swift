//
//  TrackerName.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

// The trackers `--tracker` names. `point` tracks by similarity images of the target, and `planar` by its image under
// the homography of the plane it lies on, so it tracks in perspective.
enum TrackerName: String, CaseIterable, Sendable {
    case point
    case planar

    // MARK: - Property
    var tracker: any Tracker {
        switch self {
        case .point:
            PointTracker()

        case .planar:
            PlanarTracker()
        }
    }

    // Whether the tracker measures the target's perspective, so its samples hold its quads. The point tracker's quads
    // are similarity images of the target, which a sample's position, scale and rotation hold whole.
    var measuresPerspective: Bool {
        switch self {
        case .point:
            false

        case .planar:
            true
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
