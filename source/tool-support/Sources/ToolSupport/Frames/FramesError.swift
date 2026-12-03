//
//  FramesError.swift
//  ToolSupport
//
//  Created by JSilver on 11/30/26.
//

// A reason a frames command a tool runs gives the tool nothing it reads. A tool reports it as an error of its own, in
// its own words.
public enum FramesError: Error, Equatable, Sendable {
    // The executable at `path` could not be started.
    case unstartable(path: String, reason: String)
    // `command` exited with a status other than 0, and `reason` is what frames printed of why.
    case failed(command: String, reason: String)
    // The machine output of `command` is no JSON text.
    case unreadableOutput(command: String, reason: String)
    // What `extract -` wrote is no picture stream of the form the stream has.
    case malformedStream(reason: String)
    // The standard output of `extract -` could not be read, for the reason the system gives.
    case unreadableStream(reason: String)
}
