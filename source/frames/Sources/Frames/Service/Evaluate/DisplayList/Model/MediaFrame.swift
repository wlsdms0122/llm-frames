//
//  MediaFrame.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// One picture of pinned media, a frame by its index in frame order or a page of a PDF, the play it is read in, and how
// the decoder reads it: as working values, in the colour space written where the media is named and tone mapped to the
// target peak, or as an analysis picture, as a transition matte and a frame a command shows are read. A page has no
// target peak, since a page is not HDR. It is what the decoder is asked for and the picture cache keeps; what a media
// source of a display list shows, this picture alone or the mixed picture of two frames, is `SourcePicture`.
package struct MediaFrame: Equatable, Sendable {
    // MARK: - Property
    package let media: PinnedMedia
    package let picture: MediaPicture
    package let play: MediaPlay
    package let reading: PictureReading

    var file: PinnedFile {
        switch media.source {
        case let .file(file, _), let .page(file, _):
            file

        case let .imageSequence(files, _):
            if case let .frame(index) = picture { files[index] } else { files[0] }
        }
    }

    // The pinned media time of the frame, 0 for a still and a page, which have one picture.
    var mediaTime: Double {
        guard case let .frame(index) = picture, let times = media.frameTimes, times.indices.contains(index) else {
            return 0
        }

        return times[index]
    }

    // MARK: - Initializer
    // A page of a PDF is its page, whatever `index` is.
    package init(
        media: PinnedMedia,
        index: Int,
        play: MediaPlay,
        reading: PictureReading = .tagged
    ) {
        self.media = media
        self.play = play
        guard media.page != nil else {
            self.picture = .frame(index)
            self.reading = reading
            return
        }

        self.picture = .page
        self.reading = if case let .working(colorSpace, _) = reading {
            .working(colorSpace: colorSpace, targetPeak: nil)
        } else {
            reading
        }
    }

    // The frame shown at `mediaTime` (FRAMES-3 Rules).
    init(
        media: PinnedMedia,
        mediaTime: Double,
        play: MediaPlay,
        reading: PictureReading = .tagged
    ) {
        self.init(media: media, index: media.frameIndex(at: mediaTime), play: play, reading: reading)
    }

    // A transition's cover or matte at `progress` through the transition, played at `place`.
    init(
        media: ResolvedTransitionMedia,
        progress: Double,
        place: String,
        reading: PictureReading
    ) {
        self.init(media: media.media, mediaTime: progress * media.duration, play: .place(place), reading: reading)
    }

    // MARK: - Public
    // MARK: - Private
}
