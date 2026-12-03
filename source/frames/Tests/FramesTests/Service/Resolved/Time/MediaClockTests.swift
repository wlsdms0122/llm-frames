//
//  MediaClockTests.swift
//  FramesTests
//
//  Created by JSilver on 11/15/26.
//

import Testing

@testable import Frames

@Suite("MediaClock Tests")
struct MediaClockTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a media clip plays from in at the start of its window, at its own speed")
    func playsFromIn() {
        // Given
        let played = PlayedRange(map: TimeMap(origin: 10, in: 1, speed: 2), out: 3, loop: false)
        let sut = MediaClock(playback: .played(played), frameTimestamps: .frames([0, 1, 2, 3]))

        // When
        let time = sut.mediaTime(atSequenceTime: 10.5)

        // Then
        #expect(time == 2)
        #expect(played.naturalLength == 1)
    }

    @Test("past its out a video holds at the timestamp of its last frame before out")
    func holdsPastOut() {
        // Given
        let played = PlayedRange(map: TimeMap(origin: 0, in: 0, speed: 1), out: 2.5, loop: false)
        let sut = MediaClock(playback: .played(played), frameTimestamps: .frames([0, 1, 2, 3]))

        // When
        let held = sut.mediaTime(atSequenceTime: 6)

        // Then
        #expect(held == 2)
    }

    @Test("past an out on a timestamp a video holds at the frame before it")
    func holdsBeforeOutOnTimestamp() {
        // Given
        let played = PlayedRange(map: TimeMap(origin: 0, in: 0, speed: 1), out: 2, loop: false)
        let sut = MediaClock(playback: .played(played), frameTimestamps: .frames([0, 1, 2, 3]))

        // When
        let held = sut.mediaTime(atSequenceTime: 6)

        // Then
        #expect(held == 1)
    }

    @Test("past its out a compound clip holds the microsecond before out, and sound does too")
    func holdsNestedPastOut() {
        // Given
        let played = PlayedRange(map: TimeMap(origin: 0, in: 0, speed: 1), out: 2, loop: false)
        let nested = MediaClock(playback: .played(played), frameTimestamps: .sequence(duration: 3))
        let sound = MediaClock(playback: .played(played), frameTimestamps: nil)

        // When
        let heldNested = nested.mediaTime(atSequenceTime: 6)
        let heldSound = sound.mediaTime(atSequenceTime: 6)

        // Then
        #expect(heldNested == 2 - .timeResolution)
        #expect(heldSound == 2 - .timeResolution)
    }

    @Test("a looping clip repeats from in to out to fill its window")
    func loopsFromInToOut() {
        // Given
        let played = PlayedRange(map: TimeMap(origin: 2, in: 0.5, speed: 1), out: 1.5, loop: true)
        let sut = MediaClock(playback: .played(played), frameTimestamps: nil)

        // When
        let times = [2.25, 3.25, 4.75].map { sut.mediaTime(atSequenceTime: $0) }

        // Then
        #expect(times == [0.75, 0.75, 1.25])
    }

    @Test("at a seam reached through noisy sums a looping video repeats from in")
    func loopsAtNoisySeam() {
        // Given
        // 0.7 + 0.5 lands a hair past 1.2, a clip time a hair under `out` 0.3.
        let file = MediaFile.video("/abs/ten.mp4", frameTimes: (0..<10).map { Double($0) / 10 })
        let played = PlayedRange(map: TimeMap(origin: 1, in: 0.1, speed: 1), out: 0.3, loop: true)
        let sut = MediaClock(playback: .played(played), frameTimestamps: FrameTimestamps(frameTimes: file.frameTimes))

        // When
        let repeated = sut.mediaTime(atSequenceTime: 0.7 + 0.5)

        // Then
        #expect(file.frameIndex(at: repeated) == 1)
    }

    @Test("a storyline clock plays its remap keys when it writes them, and otherwise its line into the handles")
    func playsStorylineRemapOverLine() {
        // Given
        let line = TimeMap(origin: 0, in: 1, speed: 1)
        let keys = KeyframeTrack(Keyframe(at: 0, value: 3.0, ease: .linear), Keyframe(at: 2, value: 1.0, ease: .linear))
        let sut = MediaClock(line: line, timeRemap: keys, frameTimestamps: .frames([0, 3.9]))

        // When
        let remapped = sut.mediaTime(atSequenceTime: 0.5)
        let lined = MediaClock(line: line, timeRemap: nil, frameTimestamps: .frames([0, 3.9])).mediaTime(atSequenceTime: -0.5)

        // Then
        #expect(remapped == 2.5)
        #expect(lined == 0.5)
    }

    @Test("frame bounds run from the first to the last frame time, and over a nested sequence's duration on whole microseconds")
    func boundsFrames() {
        // Given
        let frameTimes = [0.5, 0.6, 0.7]

        // When
        let pinned = FrameTimestamps(frameTimes: frameTimes)?.bounds
        let still = FrameTimestamps(frameTimes: [])
        let nested = FrameTimestamps.sequence(duration: 2).bounds

        // Then
        #expect(pinned == 0.5...0.7)
        #expect(still == nil)
        #expect(nested == 0...(2 - .timeResolution))
    }

    @Test("a nested sequence shorter than a microsecond holds its one frame at 0")
    func boundsShortSequence() {
        // Given
        let duration = 0.0000005

        // When
        let sut = FrameTimestamps.sequence(duration: duration).bounds

        // Then
        #expect(sut == 0...0)
    }

    @Test("a looping sound on the sequence repeats through the window the plan gives it")
    func loopsSequenceSound() throws {
        // Given
        let document = try Fixture.json(##"""
            { "kind": "sequence", "storyline": [ { "kind": "solid", "color": "#000000", "duration": 40 } ],
              "clips": [ { "kind": "audio", "media": "/abs/bgm.m4a", "loop": true }, { "at": [1, 5], "kind": "audio", "media": "/abs/ding.wav" } ] }
            """##)

        // When
        let plan = try Fixture.planner.plan(document: document)

        // Then
        #expect(plan.clips[0].mediaClock?.mediaTime(atSequenceTime: 25) == 5)
        #expect(plan.clips[1].mediaClock?.mediaTime(atSequenceTime: 2) == 1)
        #expect(plan.clips[1].window == TimeRange(start: 1, end: 5))
    }

    @Test("a connected compound clip lasts its nested sequence from a single start")
    func timesConnectedCompoundClip() throws {
        // Given
        let document = try Fixture.json(##"""
            { "kind": "sequence", "storyline": [ { "kind": "solid", "color": "#000000", "duration": 10, "connected": [
              { "at": 1, "kind": "media", "media": { "kind": "sequence", "storyline": [ { "kind": "solid", "color": "#FFFFFF", "duration": 3 } ] } }
            ] } ] }
            """##)

        // When
        let plan = try Fixture.planner.plan(document: document)

        // Then
        #expect(plan.clips[0].kind == .media(.sequence))
        #expect(plan.clips[0].window == TimeRange(start: 1, end: 4))
        #expect(plan.clips[0].media?.sequence?.storyline[0].place.description == "storyline[0].connected[0].media.storyline[0]")
    }

    @Test("a remap key eased by step clamps an instant past its end from T to the media time before it, and a line reads on")
    func clampsRemapStepEnd() {
        // Given
        let remapped = MediaClock(
            playback: .remapped(KeyframeTrack(Keyframe(at: 0, value: 2, ease: .step), Keyframe(at: 1, value: 5), Keyframe(at: 3, value: 7))),
            frameTimestamps: .frames([0, 10])
        )
        let line = MediaClock(playback: .line(TimeMap(origin: 0, in: 0, speed: 1)), frameTimestamps: .frames([0, 10]))

        // When
        let fromBefore = remapped.mediaTime(atSequenceTime: 1.01, onSideOf: 0.99)
        let fromAfter = remapped.mediaTime(atSequenceTime: 0.99, onSideOf: 1.01)
        let onLine = line.mediaTime(atSequenceTime: 1.01, onSideOf: 0.99)

        // Then
        #expect(fromBefore == 2)
        #expect(fromAfter == 5)
        #expect(onLine == line.mediaTime(atSequenceTime: 1.01))
    }
}
