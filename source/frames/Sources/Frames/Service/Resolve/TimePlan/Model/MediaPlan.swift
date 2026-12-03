//
//  MediaPlan.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// Media with what time knows of it. `reference` is the media as the document wrote it (`broll/surf.mov`), the same on
// every machine, and nil for media written in place. `frameTimestamps` is the timestamps of its frames, or a nested
// sequence's duration, nil for a still and a page, which go on, for sound and for a video whose picture track presents
// no frame. `hasSound` says whether it plays sound: a file with a sound track, or a nested sequence that holds one.
// `colorSpace`, `isToneMapped` and `isFrameBlended` are how the clip that shows it reads its pictures: the space that
// overrides the file's tags, nil where they apply; its `toneMap`, nil for a nested sequence, whose pictures are
// working values already, and for a page, which takes none; and its `frameBlending`, nil for media without frames, a
// still, a page and a nested sequence, which take none.
struct MediaPlan: Equatable, Sendable {
    // MARK: - Property
    let kind: MediaKind
    let reference: String?
    let source: MediaPlanSource
    let duration: Double
    let hasSound: Bool
    let colorSpace: ColorSpace?
    let isToneMapped: Bool?
    let isFrameBlended: Bool?

    var frameTimestamps: FrameTimestamps? {
        switch source {
        case let .file(file):
            FrameTimestamps(frameTimes: file.frameTimes)

        case let .sequence(plan):
            .sequence(duration: plan.duration)
        }
    }

    // MARK: - Initializer
    init(
        kind: MediaKind,
        reference: String?,
        source: MediaPlanSource,
        duration: Double,
        hasSound: Bool = false,
        colorSpace: ColorSpace? = nil,
        isToneMapped: Bool? = nil,
        isFrameBlended: Bool? = nil
    ) {
        self.kind = kind
        self.reference = reference
        self.source = source
        self.duration = duration
        self.hasSound = hasSound
        self.colorSpace = colorSpace
        self.isToneMapped = isToneMapped
        self.isFrameBlended = isFrameBlended
    }

    // MARK: - Public
    // The media as `clip` reads it, its pictures tone mapped unless it says not, and a page's never, since a page is
    // not HDR, and its frames blended where it says so and the media has frames. A nested sequence takes none of them.
    func read(by clip: ClipMedia) -> MediaPlan {
        guard kind != .sequence else { return self }

        return MediaPlan(
            kind: kind,
            reference: reference,
            source: source,
            duration: duration,
            hasSound: hasSound,
            colorSpace: clip.colorSpace,
            isToneMapped: kind == .page ? nil : clip.isToneMapped ?? true,
            isFrameBlended: frameTimestamps == nil ? nil : clip.isFrameBlended ?? false
        )
    }
    // MARK: - Private
}
