//
//  StorylineClip.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// A storyline clip as written, its keyframes on the clip's own clock. `media` is nil for a solid, whose colour is
// `color`, and whether media is timed or still is known once it is probed. `position`, `scale`, `rotation`, `opacity`, `blend`, `radius`, `border`
// and `shadow` are its transform and how its box is drawn, as on a media clip, `cornerPin` the four points its box's
// corners go to in place of a position, and `isMotionBlurred` its `motionBlur`. `transition` and `filter` are preset
// choices as written, which resolve merges over the theme's defaults, `filter` with its keyframes.
struct StorylineClip: Equatable, Sendable {
    // MARK: - Property
    let place: Place
    let id: String?
    let media: ClipMedia?
    let color: LookProperty?
    let duration: Double?
    let transition: JSONValue?
    let keyframes: [KeyframeInstant]
    let crop: PropertyValue<AreaForm>?
    let mask: LookProperty?
    let trackMatte: TrackMatte?
    let motion: MotionData?
    let filter: LookProperty?
    let anchor: String?
    let position: PropertyValue<PositionForm>?
    let cornerPin: PropertyValue<[PositionForm]>?
    let scale: PropertyValue<Scale>?
    let rotation: PropertyValue<Double>?
    let opacity: PropertyValue<Double>?
    let blend: String?
    let isMotionBlurred: Bool
    let radius: LookProperty?
    let border: LookProperty?
    let shadow: LookProperty?
    let connected: [Clip]

    // MARK: - Initializer
    init(
        place: Place,
        id: String?,
        media: ClipMedia?,
        color: LookProperty? = nil,
        duration: Double?,
        transition: JSONValue?,
        keyframes: [KeyframeInstant],
        crop: PropertyValue<AreaForm>? = nil,
        mask: LookProperty? = nil,
        trackMatte: TrackMatte? = nil,
        motion: MotionData? = nil,
        filter: LookProperty? = nil,
        anchor: String? = nil,
        position: PropertyValue<PositionForm>? = nil,
        cornerPin: PropertyValue<[PositionForm]>? = nil,
        scale: PropertyValue<Scale>? = nil,
        rotation: PropertyValue<Double>? = nil,
        opacity: PropertyValue<Double>? = nil,
        blend: String? = nil,
        isMotionBlurred: Bool = false,
        radius: LookProperty? = nil,
        border: LookProperty? = nil,
        shadow: LookProperty? = nil,
        connected: [Clip]
    ) {
        self.place = place
        self.id = id
        self.media = media
        self.color = color
        self.duration = duration
        self.transition = transition
        self.keyframes = keyframes
        self.crop = crop
        self.mask = mask
        self.trackMatte = trackMatte
        self.motion = motion
        self.filter = filter
        self.anchor = anchor
        self.position = position
        self.cornerPin = cornerPin
        self.scale = scale
        self.rotation = rotation
        self.opacity = opacity
        self.blend = blend
        self.isMotionBlurred = isMotionBlurred
        self.radius = radius
        self.border = border
        self.shadow = shadow
        self.connected = connected
    }

    // MARK: - Public
    // MARK: - Private
}
