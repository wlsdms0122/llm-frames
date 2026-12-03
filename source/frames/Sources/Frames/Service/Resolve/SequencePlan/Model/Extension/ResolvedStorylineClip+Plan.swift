//
//  ResolvedStorylineClip+Plan.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A storyline clip as resolve decided it. Its crop is conformed to its box, the frame or under content fit the pixel
// size of its first crop, so evaluation fills the box with it as it is, and a clip written without a crop shows its
// whole picture, conformed the same way. A clip with a corner pin conforms it to the box its corner pin places. A
// solid fills the frame. A static crop is one keyframe at the clip's instant, and so is every other static property,
// but the crop of a clip with `motion` true on the reference frame, which stays a static value.
extension ResolvedStorylineClip {
    // MARK: - Property
    // MARK: - Initializer
    init(
        plan: StorylinePlan,
        content planned: StorylineContent,
        format: FormatPlan,
        hashes: any FileHashProvider
    ) throws {
        let content: ResolvedStorylineContent
        switch planned {
        case let .solid(color):
            content = .solid(ResolvedSolid(color: color, size: format.size, conform: format.conform))

        case let .media(.file(file), picture):
            content = .media(ResolvedStorylineMedia(
                media: .pinned(try PinnedMedia(file: file, hashes: hashes)),
                colorSpace: plan.source.media?.colorSpace,
                isToneMapped: plan.source.media?.isToneMapped,
                isFrameBlended: plan.source.media?.isFrameBlended,
                timeRemap: plan.timeRemap,
                picture: try Self.picture(
                    of: plan,
                    picture: picture,
                    whole: file.size ?? format.size,
                    file: file,
                    format: format,
                    hashes: hashes
                )
            ))

        case let .media(.nested(nested), picture):
            content = .media(ResolvedStorylineMedia(
                media: .nested(try ResolvedSequence(plan: nested, hashes: hashes)),
                colorSpace: plan.source.media?.colorSpace,
                isToneMapped: plan.source.media?.isToneMapped,
                isFrameBlended: plan.source.media?.isFrameBlended,
                timeRemap: plan.timeRemap,
                picture: try Self.picture(
                    of: plan,
                    picture: picture,
                    whole: nested.format.size,
                    file: nil,
                    format: format,
                    hashes: hashes
                )
            ))
        }

        self.init(
            place: plan.place.description,
            id: plan.id,
            content: content,
            in: plan.source.clipRange.start,
            out: plan.source.clipRange.end,
            speed: plan.source.speed,
            start: plan.edit.start,
            end: plan.edit.end,
            isMotionBlurred: plan.isMotionBlurred,
            transition: try plan.transition.map { try ResolvedTransition(plan: $0, hashes: hashes) }
        )
    }

    // MARK: - Public
    // MARK: - Private
    // The picture of an entry with media, `whole` its picture's size and `file` its media file, nil for a nested
    // sequence, which no motion lies on.
    private static func picture(
        of plan: StorylinePlan,
        picture: StorylinePicture,
        whole: Size,
        file: MediaFile?,
        format: FormatPlan,
        hashes: any FileHashProvider
    ) throws -> ResolvedStorylinePicture {
        let placement: ResolvedStorylinePlacement = switch picture.placement {
        case let .cornerPin(pin):
            .cornerPin(ResolvedCornerPin(
                size: pin.size,
                points: .keyframes(pin.points.keyframes(at: plan.instant) { $0 })
            ))

        case let .transform(box, scale, rotation):
            .transform(
                box: ResolvedBox(
                    size: box.size,
                    position: .keyframes(box.position.keyframes(at: plan.instant) { $0 }),
                    anchor: box.anchor
                ),
                scale: scale.keyframes(at: plan.instant) { $0 },
                rotation: rotation.keyframes(at: plan.instant) { $0 }
            )
        }
        let size = placement.size
        let conformer = CropConformer()
        let box = Rectangle(x: 0, y: 0, width: size.width, height: size.height)
        let conform = { (rectangle: Rectangle) in
            Crop(conformer.conformed(rectangle, to: box, by: format.conform))
        }
        let crop = picture.crop?
            .carried(at: plan.instant, isOnReferenceFrame: picture.isCropOnReferenceFrame) { conform($0) }
            ?? .keyframes(KeyframeTrack(Keyframe(at: plan.instant, value: conform(Rectangle(x: 0, y: 0, width: whole.width, height: whole.height)))))

        return ResolvedStorylinePicture(
            placement: placement,
            crop: crop,
            mask: picture.mask,
            trackMatte: plan.trackMatte,
            motion: try picture.motion.flatMap { motion in
                try file.map { try ResolvedClipMotion(motion: motion, file: $0, hashes: hashes) }
            },
            filter: try picture.filter.pinningFiles(hashes: hashes),
            opacity: picture.opacity.keyframes(at: plan.instant) { $0 },
            blend: picture.blend,
            radius: picture.radius,
            border: picture.border,
            shadow: picture.shadow
        )
    }
}
