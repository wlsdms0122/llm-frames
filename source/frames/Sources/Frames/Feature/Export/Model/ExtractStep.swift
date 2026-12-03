//
//  ExtractStep.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// How `extract` steps over its range (FRAMES-23): by a step in seconds, writing the frame shown at each time, or with
// `--step frame` by the frames themselves, writing every frame whose own time lies in the range once.
package enum ExtractStep: Equatable, Sendable {
    case seconds(Double)
    case frame
}
