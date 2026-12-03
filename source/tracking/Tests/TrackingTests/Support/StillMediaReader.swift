//
//  StillMediaReader.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

@testable import Tracking

// A media reader that gives `frames` for any medium, or stops with `error`, and pictures that are never read, for a
// test of the checks made before a tracker runs.
struct StillMediaReader: MediaReader {
    // MARK: - Property
    private let result: Result<MediumFrames, TrackError>

    // MARK: - Initializer
    init(_ result: Result<MediumFrames, TrackError>) {
        self.result = result
    }

    // MARK: - Public
    func frames(of media: MediaArgument) throws -> MediumFrames {
        try result.get()
    }

    func pictures(
        of media: MediaArgument,
        frameTimes: [Double],
        colorSpace: String?
    ) -> any PictureSource {
        PictureList(frameTimes: frameTimes, pictures: [])
    }

    // MARK: - Private
}
