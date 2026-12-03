//
//  ExtractOutput.swift
//  FramesCommand
//
//  Created by JSilver on 11/28/26.
//

// Where `extract` writes its frames, as its second argument names it: PNG files in a directory, by its absolute path,
// or a stream of PAM images on standard output, by `-` (FRAMES-23 The picture stream).
enum ExtractOutput: Equatable, Sendable {
    case directory(String)
    case stream

    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
