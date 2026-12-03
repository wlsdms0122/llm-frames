//
//  ClipPlan.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// A connected or sequence clip on the sequence clock. `space` is its own coordinate space, which its mask is in and
// which it gives its children, except that a clip with a corner pin (`isPinned`) gives its children the space its
// corner pin is written in (FRAMES-10). `window` is where its `at` puts it, and `visible` is the part of the window it
// is seen or heard in, from its first instant seen to its last. `uncovered` holds the ranges strictly inside `visible`
// whose frames no span of its motion covers and where it is left out (FRAMES-12), in time order and apart, empty for a
// clip that is seen over the whole of `visible`. `storyline` is the index of the storyline clip a connected clip
// belongs to, and `clock` maps its instants to sequence time. `instant`, the start of its window, is where its areas
// take effect. `keyframes` are in sequence time.
struct ClipPlan: Equatable, Sendable {
    // MARK: - Property
    let place: Place
    let id: String?
    let kind: ClipKind
    let space: OwnSpace
    let isPinned: Bool
    let storyline: Int?
    let parent: ClipParent?
    let trackMatte: TrackMatte?
    let isMotionBlurred: Bool
    let clock: TimeMap
    let window: TimeRange
    let visible: TimeRange
    let uncovered: [TimeRange]
    let instant: Double
    let animation: AnimationPlan
    let media: MediaPlan?
    let timing: MediaTiming?
    let keyframes: [KeyframeInstant]

    // The media time a timed media clip shows, nil for a still, a title, a shape or an adjustment.
    var mediaClock: MediaClock? {
        timing.map { timing in MediaClock(timing: timing, frameTimestamps: media?.frameTimestamps) }
    }

    // MARK: - Initializer
    init(
        place: Place,
        id: String?,
        kind: ClipKind,
        space: OwnSpace,
        isPinned: Bool = false,
        storyline: Int?,
        parent: ClipParent? = nil,
        trackMatte: TrackMatte?,
        isMotionBlurred: Bool = false,
        clock: TimeMap,
        window: TimeRange,
        visible: TimeRange,
        uncovered: [TimeRange] = [],
        instant: Double,
        animation: AnimationPlan,
        media: MediaPlan?,
        timing: MediaTiming?,
        keyframes: [KeyframeInstant]
    ) {
        self.place = place
        self.id = id
        self.kind = kind
        self.space = space
        self.isPinned = isPinned
        self.storyline = storyline
        self.parent = parent
        self.trackMatte = trackMatte
        self.isMotionBlurred = isMotionBlurred
        self.clock = clock
        self.window = window
        self.visible = visible
        self.uncovered = uncovered
        self.instant = instant
        self.animation = animation
        self.media = media
        self.timing = timing
        self.keyframes = keyframes
    }

    // MARK: - Public
    func narrowed(
        to visible: TimeRange,
        uncovered: [TimeRange]
    ) -> ClipPlan {
        ClipPlan(
            place: place,
            id: id,
            kind: kind,
            space: space,
            isPinned: isPinned,
            storyline: storyline,
            parent: parent,
            trackMatte: trackMatte,
            isMotionBlurred: isMotionBlurred,
            clock: clock,
            window: window,
            visible: visible,
            uncovered: uncovered,
            instant: instant,
            animation: animation,
            media: media,
            timing: timing,
            keyframes: keyframes
        )
    }

    func parented(by parent: ClipParent?) -> ClipPlan {
        ClipPlan(
            place: place,
            id: id,
            kind: kind,
            space: space,
            isPinned: isPinned,
            storyline: storyline,
            parent: parent,
            trackMatte: trackMatte,
            isMotionBlurred: isMotionBlurred,
            clock: clock,
            window: window,
            visible: visible,
            uncovered: uncovered,
            instant: instant,
            animation: animation,
            media: media,
            timing: timing,
            keyframes: keyframes
        )
    }

    // MARK: - Private
}
