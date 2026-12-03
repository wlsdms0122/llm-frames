//
//  ResolvedClip.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A clips entry: a title, shape or media clip, an adjustment, or a null, its content with how it is placed. `start` and
// `end` are its visible window, already narrowed, and `uncovered` the ranges strictly inside it whose frames no span of
// its motion covers and where it is left out, in time order and apart (FRAMES-12). `storyline` is the index of the
// storyline entry a connected clip belongs to, nil for a sequence clip, and `parent` the id of the clip whose space it
// is placed in, nil for an unparented clip. Its content carries how it is placed in that space, and a shape or a null
// placed by its geometry carries where it goes in its geometry. `motion` is its motion, nil for none, and
// `isMotionBlurred` its `motionBlur`. Keyframes are in sequence time.
struct ResolvedClip: Equatable, Sendable {
    // MARK: - Property
    let place: String
    let id: String?
    let content: ResolvedClipContent
    let start: Double
    let end: Double
    let uncovered: [TimeRange]
    let storyline: Int?
    let parent: String?
    let motion: ResolvedClipMotion?
    let isMotionBlurred: Bool
    let animation: ResolvedAnimation

    // The clip's own coordinate space, which its mask is in and which it gives its children.
    var space: OwnSpace {
        OwnSpace(content: content)
    }

    // The media time a timed media clip shows, which a clip with its motion on that media follows, nil for any other
    // clip.
    var clock: MediaClock? {
        guard case let .picture(.media(media), _, _) = content else { return nil }
        return media.clock
    }

    // How a picture or an adjustment composites, its masks and track matte with it, nil for a null, which draws nothing.
    var composite: ResolvedComposite? {
        switch content {
        case let .picture(_, _, composite), let .adjustment(_, _, composite):
            composite

        case .null:
            nil
        }
    }

    // MARK: - Initializer
    init(
        place: String,
        id: String?,
        content: ResolvedClipContent,
        start: Double,
        end: Double,
        uncovered: [TimeRange] = [],
        storyline: Int?,
        parent: String?,
        motion: ResolvedClipMotion?,
        isMotionBlurred: Bool = false,
        animation: ResolvedAnimation
    ) {
        self.place = place
        self.id = id
        self.content = content
        self.start = start
        self.end = end
        self.uncovered = uncovered
        self.storyline = storyline
        self.parent = parent
        self.motion = motion
        self.isMotionBlurred = isMotionBlurred
        self.animation = animation
    }

    // MARK: - Public
    // Whether the clip is drawn and heard at the time: inside its visible window and outside the ranges it is left out.
    func isVisible(at time: Double) -> Bool {
        TimeRange(start: start, end: end).contains(time) && !uncovered.contains { $0.contains(time) }
    }

    // The same clip with `animation` in place of its own.
    func with(animation: ResolvedAnimation) -> ResolvedClip {
        ResolvedClip(
            place: place,
            id: id,
            content: content,
            start: start,
            end: end,
            uncovered: uncovered,
            storyline: storyline,
            parent: parent,
            motion: motion,
            isMotionBlurred: isMotionBlurred,
            animation: animation
        )
    }

    // MARK: - Private
}
