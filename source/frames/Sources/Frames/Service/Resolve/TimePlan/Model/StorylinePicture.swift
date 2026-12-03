//
//  StorylinePicture.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// How a storyline clip's picture is placed and drawn, with keyframes in sequence time. `placement` places the box its
// conformed crop fills. `crop` and `mask` are found in its media, nil for the whole picture and for no mask, and
// `isCropOnReferenceFrame` says the crop of a clip with `motion` is written without keyframes and true on the
// reference frame. `opacity` is 1 when not written, and `blend` is the blend mode its storyline picture takes over
// what lies below. `filter`, `radius`, `border` and `shadow` are timed values, `off` for none, their lengths in output
// pixels.
struct StorylinePicture: Equatable, Sendable {
    // MARK: - Property
    let placement: StorylinePlacement
    let crop: PropertyValue<Rectangle>?
    let isCropOnReferenceFrame: Bool
    let mask: [ResolvedMask]?
    let motion: ClipMotion?
    let filter: TimedValue
    let opacity: PropertyValue<Double>
    let blend: String
    let radius: TimedValue
    let border: TimedValue
    let shadow: TimedValue

    // MARK: - Initializer
    init(
        placement: StorylinePlacement,
        crop: PropertyValue<Rectangle>?,
        isCropOnReferenceFrame: Bool,
        mask: [ResolvedMask]?,
        motion: ClipMotion?,
        filter: TimedValue,
        opacity: PropertyValue<Double>,
        blend: String,
        radius: TimedValue,
        border: TimedValue,
        shadow: TimedValue
    ) {
        self.placement = placement
        self.crop = crop
        self.isCropOnReferenceFrame = isCropOnReferenceFrame
        self.mask = mask
        self.motion = motion
        self.filter = filter
        self.opacity = opacity
        self.blend = blend
        self.radius = radius
        self.border = border
        self.shadow = shadow
    }

    // MARK: - Public
    // The same picture placed by `placement`.
    func with(placement: StorylinePlacement) -> StorylinePicture {
        StorylinePicture(
            placement: placement,
            crop: crop,
            isCropOnReferenceFrame: isCropOnReferenceFrame,
            mask: mask,
            motion: motion,
            filter: filter,
            opacity: opacity,
            blend: blend,
            radius: radius,
            border: border,
            shadow: shadow
        )
    }

    // MARK: - Private
}
