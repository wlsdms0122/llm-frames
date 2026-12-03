//
//  ResolvedClipMotion+Plan.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A motion with its motion's media pinned.
extension ResolvedClipMotion {
    // MARK: - Property
    // MARK: - Initializer
    init(
        motion: ClipMotion,
        file: MediaFile,
        hashes: any FileHashProvider
    ) throws {
        self.init(media: try PinnedMedia(file: file, hashes: hashes), motion: motion)
    }

    init(
        motion: TimedClipMotion,
        hashes: any FileHashProvider
    ) throws {
        try self.init(motion: motion.motion, file: motion.file, hashes: hashes)
    }

    // MARK: - Public
    // MARK: - Private
}
