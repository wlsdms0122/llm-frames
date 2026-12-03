//
//  MediaClock.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// The media time a timed media clip shows at a sequence time: its playback's time clamped to the bounds of
// `frameTimestamps`, the first and last media time a picture exists at, so a decoder is only asked for frames that
// exist, and held past `out` at the last picture before it. `frameTimestamps` is nil for sound and a video whose
// picture track presents no frame, whose time is not clamped and holds the microsecond before `out`.
struct MediaClock: Equatable, Sendable {
    // MARK: - Property
    let playback: MediaPlayback
    let frameTimestamps: FrameTimestamps?

    // MARK: - Initializer
    init(
        playback: MediaPlayback,
        frameTimestamps: FrameTimestamps?
    ) {
        self.playback = playback
        self.frameTimestamps = frameTimestamps
    }

    // A storyline clip's: its `timeRemap` keys when it writes them, and otherwise its line, which goes on into its
    // handles.
    init(
        line: TimeMap,
        timeRemap: KeyframeTrack<Double>?,
        frameTimestamps: FrameTimestamps?
    ) {
        self.init(playback: timeRemap.map(MediaPlayback.remapped) ?? .line(line), frameTimestamps: frameTimestamps)
    }

    // A timed media clip's that is not on the storyline: its played range or its `timeRemap` keys.
    init(
        timing: MediaTiming,
        frameTimestamps: FrameTimestamps?
    ) {
        self.init(playback: timing.playback, frameTimestamps: frameTimestamps)
    }

    // MARK: - Public
    func mediaTime(atSequenceTime time: Double) -> Double {
        clamped(playback.mediaTime(atSequenceTime: time, held: held(before:)))
    }

    func mediaTime(
        atSequenceTime time: Double,
        onSideOf frameTime: Double
    ) -> Double {
        clamped(playback.mediaTime(atSequenceTime: time, onSideOf: frameTime, held: held(before:)))
    }

    // The sequence time its playback reaches a media time at, nil where the playback does not move one way.
    func sequenceTime(ofMediaTime time: Double) -> Double? {
        playback.sequenceTime(ofMediaTime: time)
    }

    // MARK: - Private
    private func clamped(_ mediaTime: Double) -> Double {
        guard let bounds = frameTimestamps?.bounds else { return mediaTime }

        return min(max(mediaTime, bounds.lowerBound), bounds.upperBound)
    }

    // The media time a played range that does not loop holds past `out`.
    private func held(before out: Double) -> Double {
        frameTimestamps?.held(before: out) ?? out - .timeResolution
    }
}
