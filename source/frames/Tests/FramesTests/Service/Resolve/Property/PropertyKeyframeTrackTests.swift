//
//  PropertyKeyframeTrackTests.swift
//  FramesTests
//
//  Created by JSilver on 12/1/26.
//

import Testing

@testable import Frames

@Suite("PropertyKeyframeTrack Tests")
struct PropertyKeyframeTrackTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a track of no keyframes is not made")
    func refusesNoKeyframes() {
        // Given
        let keyframes: [PropertyKeyframe<Double>] = []

        // When
        let sut = PropertyKeyframeTrack(keyframes: keyframes)

        // Then
        #expect(sut == nil)
    }

    @Test("the earliest keyframe is the first written of those at the earliest instant, whatever order they are written in")
    func findsEarliest() {
        // Given
        let sut = PropertyKeyframeTrack(
            PropertyKeyframe(index: 0, at: 2, value: 10.0, ease: .linear),
            PropertyKeyframe(index: 1, at: 1, value: 20.0, ease: .linear),
            PropertyKeyframe(index: 2, at: 1, value: 30.0, ease: .linear)
        )

        // When
        let earliest = sut.earliest

        // Then
        #expect(earliest.index == 1)
        #expect(sut.first.index == 0)
    }

    @Test("mapping the values keeps each keyframe's place, instant and ease")
    func mapsValues() {
        // Given
        let sut = PropertyKeyframeTrack(
            PropertyKeyframe(index: 3, at: 0, value: 1.0, ease: .easeIn),
            PropertyKeyframe(index: 5, at: 1, value: 2.0, ease: .linear)
        )

        // When
        let mapped = sut.mapValues { $0 * 10 }

        // Then
        #expect(mapped == PropertyKeyframeTrack(
            PropertyKeyframe(index: 3, at: 0, value: 10.0, ease: .easeIn),
            PropertyKeyframe(index: 5, at: 1, value: 20.0, ease: .linear)
        ))
    }
}
