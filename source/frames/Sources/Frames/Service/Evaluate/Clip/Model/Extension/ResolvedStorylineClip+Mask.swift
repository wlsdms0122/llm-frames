//
//  ResolvedStorylineClip+Mask.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// A storyline entry's masks as its inner item takes them: in its media pixels, carried to the frame by the map of its
// media pixels, before its transition motion. Each keyframe of the mask geometry of an entry with `motion` is brought
// back through the motion at its own media time and interpolated there, and the motion at the media time shown carries
// the masks whole.
extension ResolvedStorylineClip {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func masks(at time: SampleTime) -> [ItemMask] {
        guard let mask = picture.mask else { return [] }

        let factor = if case let .transform(_, scale, _) = picture.placement { scale.value(at: time).factor } else { 1.0 }
        guard let motion = picture.motion, let clock else {
            let transform = pictureTransform(at: time)
            return mask.map { ItemMask(mask: $0.sampled(at: time), transform: transform, factor: factor) }
        }

        let transform = motion.transform(on: clock, at: time).concatenating(pictureTransform(at: time))
        return motion.masks(of: mask, on: clock, at: time).map { mask in
            ItemMask(mask: mask, transform: transform, factor: factor)
        }
    }

    // MARK: - Private
}
