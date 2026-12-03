//
//  ResolvedStorylineMedia.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// The media a storyline entry shows. `colorSpace` is the space that overrides its file's tags, nil where they apply,
// `isToneMapped` its `toneMap`, nil for a page, which takes none, and for a nested sequence, whose pictures are working
// values already, and `isFrameBlended` its `frameBlending`, nil for media without frames, a still, a page and a nested
// sequence, which take none. `timeRemap` is keyframes in sequence time whose values are media seconds, nil for none,
// when clip time is media time. `picture` is how its picture is placed and drawn.
struct ResolvedStorylineMedia: Equatable, Sendable {
    // MARK: - Property
    let media: ResolvedMediaContent
    let colorSpace: ColorSpace?
    let isToneMapped: Bool?
    let isFrameBlended: Bool?
    let timeRemap: KeyframeTrack<Double>?
    let picture: ResolvedStorylinePicture

    // MARK: - Initializer
    init(
        media: ResolvedMediaContent,
        colorSpace: ColorSpace? = nil,
        isToneMapped: Bool? = nil,
        isFrameBlended: Bool? = nil,
        timeRemap: KeyframeTrack<Double>? = nil,
        picture: ResolvedStorylinePicture
    ) {
        self.media = media
        self.colorSpace = colorSpace
        self.isToneMapped = isToneMapped
        self.isFrameBlended = isFrameBlended
        self.timeRemap = timeRemap
        self.picture = picture
    }

    // MARK: - Public
    // MARK: - Private
}
