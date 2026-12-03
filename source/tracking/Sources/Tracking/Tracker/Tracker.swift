//
//  Tracker.swift
//  Tracking
//
//  Created by JSilver on 11/16/26.
//

// Tracks a target through the frames of a video or an image sequence.
protocol Tracker: Sendable {
    // Tracks `target`, a quad on frame `start` of `source`, backwards and forwards over the frames whose media times
    // lie in `range`, out to where it reports the target lost in each direction. Each frame gives the target's quad
    // there, its corners in the order of `target`'s. Frames come back in time order, frame `start` among them.
    // `target` lies inside the picture.
    func track(
        _ target: Quad,
        in source: any PictureSource,
        atFrame start: Int,
        over range: ClosedRange<Double>
    ) throws -> [TrackedFrame]
}
