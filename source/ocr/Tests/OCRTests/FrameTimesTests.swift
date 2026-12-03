//
//  FrameTimesTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import Testing

@testable import OCR

@Suite("FrameTimes Tests")
struct FrameTimesTests {
    // MARK: - Property
    private let clip = Medium(size: Size(width: 400, height: 300), kind: .timed(duration: 1))
    private let card = Medium(size: Size(width: 400, height: 300), kind: .still)

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a video is read at the start with no time, at --at, or at each step of a range",
        arguments: [
            (TimeSelection.start, [0.0]),
            (.at(0.6), [0.6]),
            (.range(FrameRange(from: nil, to: nil, step: 0.25)), [0, 0.25, 0.5, 0.75]),
            (.range(FrameRange(from: 0.25, to: 0.75, step: 0.2)), [0.25, 0.45, 0.65]),
            (.range(FrameRange(from: 0, to: 0.3, step: 0.1)), [0, 0.1, 0.2])
        ]
    )
    func readsTimes(
        selection: TimeSelection,
        times: [Double]
    ) throws {
        // Given
        let sut = FrameTimes()

        // When
        let read = try sut.times(selection, of: clip, file: "/abs/clip.mov")

        // Then
        #expect(read == times)
    }

    @Test("a still is read once, at time 0")
    func readsStill() throws {
        // Given
        let sut = FrameTimes()

        // When
        let read = try sut.times(.start, of: card, file: "/abs/card.png")

        // Then
        #expect(read == [0])
    }

    @Test(
        "times outside the media, an empty range, a zero step and a time on a still stop, naming the option",
        arguments: [
            (false, TimeSelection.at(1), #"--at: media second 1 is at or after the end of "/abs/m" at 1"#),
            (false, .at(-0.5), #"--at: media second -0.5 is before the start of "/abs/m""#),
            (false, .range(FrameRange(from: nil, to: 2, step: 1)), #"--to: media second 2 is after the end of "/abs/m" at 1"#),
            (false, .range(FrameRange(from: 1, to: nil, step: 1)), #"--from: media second 1 is at or after the end of "/abs/m" at 1"#),
            (false, .range(FrameRange(from: 0.5, to: 0.5, step: 0.1)), "--from: 0.5 is not before --to 0.5"),
            (false, .range(FrameRange(from: nil, to: nil, step: 0)), "--step: the step must be at least a microsecond, found 0"),
            (
                true,
                .at(0),
                #"media "/abs/m" is a still, whose one picture is at time 0, so it takes neither --at nor a range"#
            ),
            (
                true,
                .range(FrameRange(from: nil, to: nil, step: 1)),
                #"media "/abs/m" is a still, whose one picture is at time 0, so it takes neither --at nor a range"#
            )
        ]
    )
    func refusesTimes(
        isStill: Bool,
        selection: TimeSelection,
        message: String
    ) {
        // Given
        let sut = FrameTimes()

        // When
        let error = #expect(throws: RecognizeError.self) {
            try sut.times(selection, of: isStill ? card : clip, file: "/abs/m")
        }

        // Then
        #expect(error?.description == message)
    }

    @Test(
        "extract is asked for a range as it was given and for one time as a range a step of the whole duration long",
        arguments: [
            (TimeSelection.start, ["--from", "0", "--step", "1"]),
            (.at(0.6), ["--from", "0.6", "--step", "1"]),
            (.range(FrameRange(from: nil, to: nil, step: 0.25)), ["--step", "0.25"]),
            (.range(FrameRange(from: 0.25, to: 0.75, step: 0.2)), ["--from", "0.25", "--to", "0.75", "--step", "0.2"])
        ]
    )
    func asksExtract(
        selection: TimeSelection,
        options: [String]
    ) {
        // Given
        let sut = FrameTimes()

        // When
        let asked = sut.extractOptions(selection, of: clip)

        // Then
        #expect(asked == options)
    }

    @Test("a still is extracted with no time options")
    func asksExtractOfStill() {
        // Given
        let sut = FrameTimes()

        // When
        let asked = sut.extractOptions(.start, of: card)

        // Then
        #expect(asked.isEmpty)
    }

    // MARK: - Private
}
