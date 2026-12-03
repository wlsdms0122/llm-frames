//
//  PictureWalk.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

// The analysis pictures of a walk of frames, given in turn. A tracker reads at most one picture for each frame of the
// walk, and stops reading where it loses the target.
protocol PictureWalk: AnyObject {
    // The picture of the next frame of the walk.
    func next() throws -> GreyImage
}
