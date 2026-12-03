//
//  PictureSource.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

// The frames of a video or an image sequence: their media times in order, and their analysis pictures, read one at a
// time along a walk of frames.
protocol PictureSource {
    var frameTimes: [Double] { get }

    // The pictures of `indices` in that order: a walk out from the first one way, each index the neighbour of the one
    // before.
    func pictures(atFrames indices: [Int]) throws -> any PictureWalk
}
