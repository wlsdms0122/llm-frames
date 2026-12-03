//
//  ClipGeometry.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// What resolve found and set for a connected or sequence clip, with keyframes in sequence time. `placement` places the
// clip's box, nil for a clip without one: a shape or a null placed by its area or its points, which its appearance
// holds, an adjustment, which applies over the whole frame, and an audio clip, which is not drawn. `placement` and the
// geometry in `appearance` are in the space a parented clip's parent gives, and an unparented clip's in output pixels.
// `crop` is in the clip's own media and `mask` in the clip's own coordinate space. Under content fit output pixels are
// the measuring space, so a clip with `isInOutputPixels` moves with the content. `onReferenceFrame` names the carried
// values of a clip with `motion` written without keyframes that are true on the reference frame.
struct ClipGeometry: Equatable, Sendable {
    // MARK: - Property
    let placement: ClipBoxPlacement?
    let crop: PropertyValue<Rectangle>?
    let mask: [ResolvedMask]?
    let motion: TimedClipMotion?
    let onReferenceFrame: Set<CarriedKey>
    let isInOutputPixels: Bool
    let title: TitlePlan?
    let nested: SequencePlan?
    let appearance: ClipAppearance

    // MARK: - Initializer
    init(
        placement: ClipBoxPlacement?,
        crop: PropertyValue<Rectangle>?,
        mask: [ResolvedMask]?,
        motion: TimedClipMotion?,
        onReferenceFrame: Set<CarriedKey>,
        isInOutputPixels: Bool,
        title: TitlePlan?,
        nested: SequencePlan?,
        appearance: ClipAppearance
    ) {
        self.placement = placement
        self.crop = crop
        self.mask = mask
        self.motion = motion
        self.onReferenceFrame = onReferenceFrame
        self.isInOutputPixels = isInOutputPixels
        self.title = title
        self.nested = nested
        self.appearance = appearance
    }

    // MARK: - Public
    // The same geometry with its placement, its mask and its appearance in place of its own.
    func with(
        placement: ClipBoxPlacement?,
        mask: [ResolvedMask]?,
        appearance: ClipAppearance
    ) -> ClipGeometry {
        ClipGeometry(
            placement: placement,
            crop: crop,
            mask: mask,
            motion: motion,
            onReferenceFrame: onReferenceFrame,
            isInOutputPixels: isInOutputPixels,
            title: title,
            nested: nested,
            appearance: appearance
        )
    }

    // MARK: - Private
}
