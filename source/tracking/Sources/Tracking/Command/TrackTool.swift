//
//  TrackTool.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

// What the executable runs: the tool's command on the arguments it was given and its environment.
public enum TrackTool {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // The exit code.
    public static func run(
        _ arguments: [String],
        environment: [String: String]
    ) -> Int32 {
        TrackCommand().run(arguments, environment: environment)
    }

    // MARK: - Private
}
