//
//  FrameBlendTests.swift
//  FramesTests
//
//  Created by JSilver on 11/29/26.
//

import Testing

@testable import Frames

@Suite("FrameBlend Tests")
struct FrameBlendTests {
    // MARK: - Property
    // The weights the spec writes are those of exact frame times, and each time is rounded to a whole microsecond.
    private static let tolerance = 1e-4

    // MARK: - Initializer
    // MARK: - Test
    @Test("at speed 0.25 of 25 fps media in a 25 fps sequence each frame dissolves into the next over four output frames")
    func blendsSlowMotion() {
        // Given
        let sut = media(fps: 25, count: 50)
        let clock = line(speed: 0.25)

        // When
        let weights = (0...4).map { weight(of: sut, by: clock, atOutputFrame: $0, fps: 25) }

        // Then
        #expect(weights == [nil, 0.25, 0.5, 0.75, nil])
    }

    @Test("24 fps media in a 30 fps sequence cycles through the weights 0.8, 0.6, 0.4 and 0.2")
    func blendsTwentyFourInThirty() {
        // Given
        let sut = media(fps: 24, count: 48)
        let clock = line(speed: 1)

        // When
        let weights = (0...5).map { weight(of: sut, by: clock, atOutputFrame: $0, fps: 30) }

        // Then
        #expect(weights[0] == nil && weights[5] == nil)
        #expect(isNear(weights[1...4], [0.8, 0.6, 0.4, 0.2]))
    }

    @Test("60 fps media in a 24 fps sequence alternates a sharp frame and a half mix")
    func blendsSixtyInTwentyFour() {
        // Given
        let sut = media(fps: 60, count: 120)
        let clock = line(speed: 1)

        // When
        let weights = (0...3).map { weight(of: sut, by: clock, atOutputFrame: $0, fps: 24) }

        // Then
        #expect(weights[0] == nil && weights[2] == nil)
        #expect(isNear(weights[1], 0.5) && isNear(weights[3], 0.5))
    }

    @Test("at speed 2.5 the weight alternates 0 and 0.5, the two frames around the media time and none passed")
    func blendsFastMotion() {
        // Given
        let sut = media(fps: 25, count: 100)
        let clock = line(speed: 2.5)

        // When
        let weights = (0...3).map { weight(of: sut, by: clock, atOutputFrame: $0, fps: 25) }
        let frames = (0...3).map { sut.frameIndex(at: clock.mediaTime(atSequenceTime: Double($0) / 25)) }

        // Then
        #expect(weights == [nil, 0.5, nil, 0.5])
        #expect(frames == [0, 2, 5, 7])
    }

    @Test("a falling time remap gives the same frame and weight as the same media time played forward")
    func blendsReverse() {
        // Given
        let sut = media(fps: 25, count: 25)
        let clock = MediaClock(
            playback: .remapped(KeyframeTrack(Keyframe(at: 0, value: 0.96), Keyframe(at: 0.96, value: 0))),
            frameTimestamps: FrameTimestamps(frameTimes: sut.frameTimes ?? [])
        )

        // When
        let mediaTime = clock.mediaTime(atSequenceTime: 0.01)
        let reversed = sut.framePick(at: mediaTime).blend?.weight

        // Then
        #expect(abs(mediaTime - 0.95) < 1e-9)
        #expect(sut.frameIndex(at: mediaTime) == 23)
        #expect(isNear(reversed, 0.75))
        #expect(reversed == sut.framePick(at: 0.95).blend?.weight)
    }

    @Test("an eased time remap mixes by where its eased media time lies between two timestamps")
    func blendsEasedRemap() {
        // Given
        let sut = media(fps: 25, count: 50)
        let clock = MediaClock(
            playback: .remapped(KeyframeTrack(Keyframe(at: 0, value: 0, ease: .easeInOut), Keyframe(at: 1, value: 1))),
            frameTimestamps: FrameTimestamps(frameTimes: sut.frameTimes ?? [])
        )

        // When
        let middle = sut.framePick(at: clock.mediaTime(atSequenceTime: 0.5)).blend?.weight
        let early = clock.mediaTime(atSequenceTime: 0.3)
        let earlyWeight = sut.framePick(at: early).blend?.weight

        // Then
        // Half way the ease gives media time 0.5, half way between the frames at 0.48 and 0.52.
        #expect(isNear(middle, 0.5))
        #expect(early < 0.3)
        let index = sut.frameIndex(at: early)
        #expect(isNear(earlyWeight, (early - Double(index) / 25) * 25))
    }

    @Test("a hold on a timestamp holds the frame alone, and a hold between two holds one mixed picture")
    func blendsHolds() {
        // Given
        let sut = media(fps: 25, count: 25)
        let onTimestamp = remapped(holding: 0.4, in: sut)
        let between = remapped(holding: 0.41, in: sut)

        // When
        let held = (0...3).map { sut.framePick(at: onTimestamp.mediaTime(atSequenceTime: Double($0) / 25)).blend }
        let mixed = (0...3).map { sut.framePick(at: between.mediaTime(atSequenceTime: Double($0) / 25)).blend?.weight }

        // Then
        #expect(held == [nil, nil, nil, nil])
        #expect(mixed.allSatisfy { isNear($0, 0.25) })
    }

    @Test("the last frame is shown alone, and the time before it mixes it in")
    func showsLastFrameAlone() {
        // Given
        let sut = media(fps: 25, count: 25)
        let clock = line(speed: 1)

        // When
        let last = sut.framePick(at: clock.mediaTime(atSequenceTime: 0.97)).blend
        let past = sut.framePick(at: clock.mediaTime(atSequenceTime: 3)).blend
        let before = sut.framePick(at: clock.mediaTime(atSequenceTime: 0.95)).blend?.weight

        // Then
        #expect(last == nil)
        #expect(past == nil)
        #expect(isNear(before, 0.75))
    }

    @Test("a media time before the first frame is clamped to its timestamp and shows it alone")
    func clampsBeforeFirstFrame() {
        // Given
        let sut = PinnedMedia(source: .file(file, frameTimes: [0.5, 0.6, 0.7]))
        let clock = MediaClock(playback: .line(TimeMap(origin: 0, in: 0, speed: 1)), frameTimestamps: FrameTimestamps(frameTimes: [0.5, 0.6, 0.7]))

        // When
        let clamped = sut.framePick(at: clock.mediaTime(atSequenceTime: 0.2)).blend
        let unclamped = sut.framePick(at: 0.2).blend

        // Then
        #expect(clamped == nil)
        #expect(unclamped == nil)
    }

    @Test("uneven timestamps weigh each real interval")
    func weighsUnevenFrames() {
        // Given
        let sut = PinnedMedia(source: .file(file, frameTimes: [0, 0.1, 0.4, 0.5]))

        // When
        let weights = [0.05, 0.25, 0.475].map { sut.framePick(at: $0).blend?.weight }

        // Then
        #expect(weights == [0.5, 0.5, 0.75])
    }

    @Test("a media time within floating point noise of a timestamp shows that frame alone")
    func ignoresNoise() {
        // Given
        let sut = PinnedMedia(source: .file(file, frameTimes: [0, 0.1, 0.2, 0.3, 0.4]))

        // When
        let above = sut.framePick(at: 0.1 + 0.2).blend
        let below = sut.framePick(at: 0.3 - 1e-9).blend

        // Then
        #expect(above == nil)
        #expect(below == nil)
        #expect(sut.frameIndex(at: 0.3 - 1e-9) == 3)
    }

    @Test("a still and a page have no frames to blend")
    func blendsNoStill() {
        // Given
        let still = PinnedMedia(source: .file(file, frameTimes: nil))
        let page = PinnedMedia(source: .page(file, page: 1))

        // When
        let blends = [still.framePick(at: 0.5).blend, page.framePick(at: 0.5).blend]

        // Then
        #expect(blends == [nil, nil])
    }

    @Test("a weight is strictly between 0 and 1", arguments: [(0.0, false), (0.5, true), (1.0, false), (-0.25, false), (0.999, true)])
    func boundsWeight(weight: Double, isBlend: Bool) {
        // When
        let sut = FrameBlend(weight: weight)

        // Then
        #expect((sut != nil) == isBlend)
    }

    // MARK: - Private
    private let file = PinnedFile(path: "/abs/take.mov", sha256: String(repeating: "a", count: 64))

    private func media(
        fps: Double,
        count: Int
    ) -> PinnedMedia {
        PinnedMedia(source: .file(file, frameTimes: (0..<count).map { Double($0) / fps }))
    }

    private func line(speed: Double) -> MediaClock {
        MediaClock(playback: .line(TimeMap(origin: 0, in: 0, speed: speed)), frameTimestamps: nil)
    }

    private func remapped(
        holding value: Double,
        in media: PinnedMedia
    ) -> MediaClock {
        MediaClock(
            playback: .remapped(KeyframeTrack(Keyframe(at: 0, value: value), Keyframe(at: 1, value: value))),
            frameTimestamps: FrameTimestamps(frameTimes: media.frameTimes ?? [])
        )
    }

    private func weight(
        of media: PinnedMedia,
        by clock: MediaClock,
        atOutputFrame frame: Int,
        fps: Double
    ) -> Double? {
        media.framePick(at: clock.mediaTime(atSequenceTime: Double(frame) / fps)).blend?.weight
    }

    private func isNear(
        _ weight: Double?,
        _ expected: Double
    ) -> Bool {
        weight.map { abs($0 - expected) < Self.tolerance } ?? false
    }

    private func isNear(
        _ weights: ArraySlice<Double?>,
        _ expected: [Double]
    ) -> Bool {
        weights.count == expected.count && zip(weights, expected).allSatisfy { isNear($0, $1) }
    }
}
