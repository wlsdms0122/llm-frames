//
//  ResolvedClipMotion.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A clip's motion as resolve pinned it (FRAMES-19): `media` is the motion's media, the clip's own or its parent's, and
// `motion` the reference frame and the spans of samples, in media time.
struct ResolvedClipMotion: Equatable, Sendable {
    // MARK: - Property
    let media: PinnedMedia
    let motion: ClipMotion

    // MARK: - Initializer
    init(
        media: PinnedMedia,
        motion: ClipMotion
    ) {
        self.media = media
        self.motion = motion
    }

    // MARK: - Public
    func similarity(atMediaTime time: Double) -> Similarity {
        motion.similarity(atMediaTime: time)
    }

    // MARK: - Private
}
