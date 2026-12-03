//
//  ResolvedClip+ClipMotion.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// A media clip of video or image sequence without a corner pin has its motion on its own media on its own clock, which
// moves its crop and masks in its media pixels while the clip stays where its own transform puts it. Any other clip,
// one with a corner pin included, has its motion on its parent's media, and the motion is a moving parent of the clip
// (FRAMES-12).
extension ResolvedClip {
    // MARK: - Property
    // The motion that moves the clip in its parent's space, nil when it has none or has it on its own media.
    var parentMotion: ResolvedClipMotion? {
        ownMotionMedia == nil ? motion : nil
    }

    // The clip's own media when its motion is on that media, nil when it has no motion or has it on its parent's.
    var ownMotionMedia: PinnedMedia? {
        guard
            motion != nil,
            case let .picture(.media(media), .transform, _) = content,
            case let .pinned(pinned) = media.media,
            pinned.frameTimes != nil
        else {
            return nil
        }

        return pinned
    }

    private var ownMediaClock: MediaClock? {
        ownMotionMedia == nil ? nil : clock
    }

    // MARK: - Initializer
    // MARK: - Public
    // The crop in its media pixels of `media`, the clip's own picture, where its motion moves it.
    func crop(
        of media: ResolvedMediaClip,
        at time: SampleTime
    ) -> Rectangle {
        guard let motion, let clock = ownMediaClock else { return media.crop.value(at: time).rectangle }

        return motion.crop(of: media.crop, on: clock, at: time)
    }

    // The clip's masks in its own space.
    func ownMasks(at time: SampleTime) -> [MaskSample] {
        guard let mask = composite?.mask else { return [] }
        guard let motion, let clock = ownMediaClock else { return mask.map { $0.sampled(at: time) } }

        return motion.masks(of: mask, on: clock, at: time)
    }

    // The motion that carries the clip's own masks in its own space at the time, the identity unless its motion is on
    // its own media.
    func ownMotion(at time: SampleTime) -> AffineTransform {
        guard let motion, let clock = ownMediaClock else { return .identity }

        return motion.transform(on: clock, at: time)
    }

    // MARK: - Private
}
