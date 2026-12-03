//
//  ProbedVideo.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// The probed facts of a video file. `frames` holds its frame timestamps and `duration` its length, both in media time:
// the file's presentation timeline, which its picture and its sound share. A time before the first frame shows the
// first frame. `fps` is its nominal frame rate, nil where the file states none. `size` is its picture's as it is
// displayed, `hasAlpha` says whether the picture carries alpha, and `colorSpace` is its colour facts, nil where the
// decoder reads none. `sound` is the format of its first sound track, nil when it has none.
package struct ProbedVideo: Equatable, Sendable {
    // MARK: - Property
    package let duration: Double
    package let fps: Double?
    package let frames: [Double]
    package let size: Size
    package let hasAlpha: Bool
    package let colorSpace: ProbedColorSpace?
    package let sound: ProbedSound?

    // MARK: - Initializer
    package init(
        duration: Double,
        fps: Double? = nil,
        frames: [Double] = [],
        size: Size,
        hasAlpha: Bool = false,
        colorSpace: ProbedColorSpace? = nil,
        sound: ProbedSound? = nil
    ) {
        self.duration = duration
        self.fps = fps
        self.frames = frames
        self.size = size
        self.hasAlpha = hasAlpha
        self.colorSpace = colorSpace
        self.sound = sound
    }

    // MARK: - Public
    // MARK: - Private
}
