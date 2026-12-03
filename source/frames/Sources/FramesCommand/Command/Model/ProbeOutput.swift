//
//  ProbeOutput.swift
//  FramesCommand
//
//  Created by JSilver on 11/28/26.
//

// What `probe` prints (FRAMES-23): the text for people, the machine output with `--json`, or with `--frames --json`
// the machine output with the media time of every frame, `fps` the rate `--fps` gives an image sequence, nil where it
// is not given.
enum ProbeOutput: Equatable, Sendable {
    case text
    case machine
    case machineWithFrames(fps: Double?)
}
