//
//  ResolvedMediaClip.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A media clip's picture: what it shows, how its pictures are read, how a timed one plays (nil for a still), its
// filter, and how it fills its box. `colorSpace` is the space that overrides the file's tags, nil where they apply,
// `isToneMapped` the clip's `toneMap`, nil for a nested sequence, whose pictures are working values already, and for a
// page, which takes none, and `isFrameBlended` its `frameBlending`, nil for media without frames, a still, a page and a
// nested sequence, which take none. `crop` is its every crop conformed to its box, in its media pixels, keyframes in
// sequence time.
struct ResolvedMediaClip: Equatable, Sendable {
    // MARK: - Property
    let media: ResolvedMediaContent
    let colorSpace: ColorSpace?
    let isToneMapped: Bool?
    let isFrameBlended: Bool?
    let timing: MediaTiming?
    let filter: TimedValue
    let crop: CarriedValue<Crop>
    let appearance: ResolvedMediaAppearance

    // The media time a timed clip shows, nil for a still.
    var clock: MediaClock? {
        timing.map { timing in MediaClock(timing: timing, frameTimestamps: media.frameTimestamps) }
    }

    // MARK: - Initializer
    init(
        media: ResolvedMediaContent,
        colorSpace: ColorSpace? = nil,
        isToneMapped: Bool? = nil,
        isFrameBlended: Bool? = nil,
        timing: MediaTiming?,
        filter: TimedValue,
        crop: CarriedValue<Crop>,
        appearance: ResolvedMediaAppearance
    ) {
        self.media = media
        self.colorSpace = colorSpace
        self.isToneMapped = isToneMapped
        self.isFrameBlended = isFrameBlended
        self.timing = timing
        self.filter = filter
        self.crop = crop
        self.appearance = appearance
    }

    // MARK: - Public
    // A still has no clock and shows media time 0.
    func mediaTime(at time: Double) -> Double {
        clock?.mediaTime(atSequenceTime: time) ?? 0
    }

    // MARK: - Private
}
