//
//  ResolvedClip+Plan.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A connected or sequence clip as resolve decided it, every static property one keyframe at the clip's instant but a
// carried value true on the reference frame, which stays a static value. A title, a media clip, or a shape or a null
// given by `width` and `height` carries its box in its transform, or its corner pin where one places it, a shape or a
// null placed by its geometry carries its placement in its own entry, and an adjustment is placed by nothing.
extension ResolvedClip {
    // MARK: - Property
    // MARK: - Initializer
    // An audio clip draws nothing and has no clips entry: its sound is one of the sequence's audio entries.
    init?(
        plan: ClipPlan,
        geometry: ClipGeometry,
        hashes: any FileHashProvider
    ) throws {
        let instant = plan.instant
        let appearance = geometry.appearance
        let onReferenceFrame = geometry.onReferenceFrame
        let box: ResolvedBox? = if case let .box(box) = geometry.placement {
            ResolvedBox(
                size: box.size,
                position: box.position.carried(at: instant, isOnReferenceFrame: onReferenceFrame.contains(.position)) { $0 },
                anchor: box.anchor
            )
        } else {
            nil
        }
        let transform = ResolvedTransform(
            box: box,
            scale: appearance.scale.keyframes(at: instant) { $0 },
            rotation: appearance.rotation.keyframes(at: instant) { $0 }
        )
        let placement: ResolvedPicturePlacement = if case let .cornerPin(pin) = geometry.placement {
            .cornerPin(ResolvedCornerPin(
                size: pin.size,
                points: pin.points.carried(at: instant, isOnReferenceFrame: onReferenceFrame.contains(.cornerPin)) { $0 }
            ))
        } else {
            .transform(transform)
        }
        let content: ResolvedClipContent
        switch appearance.drawing {
        case let .picture(composite):
            let resolved = ResolvedComposite(
                lane: composite.lane,
                opacity: composite.opacity.keyframes(at: instant) { $0 },
                blend: composite.blend,
                mask: geometry.mask,
                trackMatte: plan.trackMatte
            )
            let filter = try appearance.filter.pinningFiles(hashes: hashes)
            content = if let picture = try Self.picture(of: plan, geometry: geometry, filter: filter, hashes: hashes) {
                .picture(picture, placement, resolved)
            } else {
                .adjustment(filter, box, resolved)
            }

        case let .null(null):
            content = .null(ResolvedNull(
                geometry: NullGeometry(plan: null, geometry: geometry, instant: instant),
                transform: transform
            ))

        case .sound:
            return nil
        }

        self.init(
            place: plan.place.description,
            id: plan.id,
            content: content,
            start: plan.visible.start,
            end: plan.visible.end,
            uncovered: plan.uncovered,
            storyline: plan.storyline,
            parent: plan.parent?.id,
            motion: try geometry.motion.map { try ResolvedClipMotion(motion: $0, hashes: hashes) },
            isMotionBlurred: plan.isMotionBlurred,
            animation: ResolvedAnimation(plan: plan.animation)
        )
    }

    // MARK: - Public
    // MARK: - Private
    // A title is the one clip set as text, a shape the one with a shape appearance, and a media clip the one with a
    // picture that fills its box, so a clip that is none of them is an adjustment, which draws no picture of its own.
    private static func picture(
        of plan: ClipPlan,
        geometry: ClipGeometry,
        filter: TimedValue,
        hashes: any FileHashProvider
    ) throws -> ResolvedPicture? {
        let appearance = geometry.appearance

        if let title = geometry.title {
            return .title(try ResolvedText(plan: title, hashes: hashes))
        }
        if let shape = appearance.shape {
            return .shape(ResolvedShape(shape: shape, geometry: geometry, instant: plan.instant))
        }
        if
            let media = try ResolvedMediaContent(media: plan.media, nested: geometry.nested, hashes: hashes),
            let fill = appearance.media
        {
            return .media(ResolvedMediaClip(
                media: media,
                colorSpace: plan.media?.colorSpace,
                isToneMapped: plan.media?.isToneMapped,
                isFrameBlended: plan.media?.isFrameBlended,
                timing: plan.timing,
                filter: filter,
                crop: fill.crop.carried(at: plan.instant, isOnReferenceFrame: geometry.onReferenceFrame.contains(.crop)) { Crop($0) },
                appearance: ResolvedMediaAppearance(
                    conform: fill.conform,
                    radius: fill.radius,
                    border: fill.border,
                    shadow: fill.shadow
                )
            ))
        }

        return nil
    }
}
