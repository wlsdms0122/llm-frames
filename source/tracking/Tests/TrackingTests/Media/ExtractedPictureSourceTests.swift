//
//  ExtractedPictureSourceTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation
import Testing
import ToolSupport
@testable import Tracking

@Suite("ExtractedPictureSource Tests")
struct ExtractedPictureSourceTests {
    // MARK: - Property
    // Frame times of extract that are not those probe gives: the frame at 0.2 at 0.21, and the frame at 0.48 missing.
    private static let moved: [Double] = (0..<80).map { index in index == 5 ? 0.21 : Double(index) / 25 }
    private static let missing: [Double] = (0..<80).filter { index in index != 12 }.map { index in Double(index) / 25 }
    // Frame times of an extract whose stream ends after the frame at 1.56.
    private static let short: [Double] = (0..<40).map { index in Double(index) / 25 }

    private let size = Size(width: 64, height: 36)
    private let times = (0..<80).map { Double($0) / 25 }

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a walk forwards is one stream, and one backwards reads ranges of 8 and then each twice the last up to 16",
        arguments: [
            (3, 79, [3...79]),
            (40, 0, [33...40, 17...32, 1...16, 0...0]),
            (77, 79, [77...79]),
            (77, 77, [77...77])
        ]
    )
    func readsInRanges(first: Int, last: Int, ranges: [ClosedRange<Int>]) throws {
        // Given
        let frames = try FakeFrames(size: size, probedTimes: times, pictures: greys)
        let sut = source(frames)
        let indices = first <= last ? Array(first...last) : Array((last...first).reversed())

        // When
        let levels = try {
            let walk = try sut.pictures(atFrames: indices)

            return try indices.map { _ in try level(of: walk.next()) }
        }()

        // Then
        #expect(levels == indices)
        #expect(frames.extracts == ranges)
        #expect(frames.ended == ranges.count)
    }

    @Test("each stream is asked of frames extract from halfway to the frame before it to halfway to the frame after it")
    func asksStreamBetweenFrames() throws {
        // Given
        let frames = try FakeFrames(size: size, probedTimes: times, pictures: greys)
        let sut = source(frames, colorSpace: "rec709")

        // When
        let walk = try sut.pictures(atFrames: Array((0...20).reversed()))
        for _ in 0...20 {
            _ = try walk.next()
        }

        // Then
        let extracts = frames.commands.filter { $0.first == "extract" }
        #expect(extracts.map { Array($0[1...2]) } == [["/media/clip.mp4", "-"], ["/media/clip.mp4", "-"]])
        #expect(extracts.map { Array($0[3...]) } == [
            ["--step", "frame", "--from", "0.5", "--to", "0.8200000000000001", "--color-space", "rec709"],
            ["--step", "frame", "--from", "0", "--to", "0.5", "--color-space", "rec709"]
        ])
    }

    @Test(
        "a walk forwards starts its stream when it is made, and one it stops reading is closed and its extract ended",
        arguments: [0, 1, 9]
    )
    func closesStreamNotRead(reads: Int) throws {
        // Given
        let frames = try FakeFrames(size: size, probedTimes: times, pictures: greys)
        let sut = source(frames)

        // When
        let levels = try {
            let walk = try sut.pictures(atFrames: Array(10...79))

            return try (0..<reads).map { _ in try level(of: walk.next()) }
        }()

        // Then
        #expect(levels == Array(10..<(10 + reads)))
        #expect(frames.commands.filter { $0.first == "extract" }.count == 1)
        #expect(frames.ended == 1)
    }

    @Test(
        "a box that disappears is tracked out to that frame, and its stream is read no further than the pictures read ahead"
    )
    func stopsAtFrameTargetIsLost() throws {
        // Given
        let size = Size(width: 640, height: 360)
        let pictures = (0..<80).map { index in
            FakeFrames.picture(size: size) { canvas in drawBox(on: canvas, at: index < 14 ? index : nil) }
        }
        let frames = try FakeFrames(size: size, probedTimes: times, pictures: pictures)
        let sut = source(frames)

        // When
        let tracked = try PointTracker().track(Quad(box(at: 2)), in: sut, atFrame: 2, over: 0...times[79])

        // Then
        #expect(tracked.map(\.time) == Array(times[0...13]))
        let extracts = frames.extracts
        #expect(extracts.count == 2)
        #expect(extracts.first?.lowerBound == 2)
        #expect((14...14 + ExtractedPictureSource.forwardReadAheadLength + 1).contains(extracts.first?.upperBound ?? 0))
        #expect(extracts.last == 0...2)
        #expect(frames.ended == 2)
    }

    @Test(
        "a picture whose frame time is not the one probe gives, or no picture, stops, naming the times",
        arguments: [
            (Self.moved, "a picture of media second 0.21 where probe gives the frame at 0.2"),
            (Self.missing, "a picture of media second 0.52 where probe gives the frame at 0.48"),
            (Self.short, "no picture of the frame at media second 1.6 that probe gives")
        ]
    )
    func stopsOnTimesNotProbed(extracted: [Double], reason: String) throws {
        // Given
        let frames = try FakeFrames(size: size, probedTimes: times, extractedTimes: extracted, pictures: greys)
        let sut = source(frames)

        // When
        let error = #expect(throws: TrackError.self) {
            let walk = try sut.pictures(atFrames: Array(0...79))
            for _ in 0...79 {
                _ = try walk.next()
            }
        }

        // Then
        #expect(error == .framesOutput(command: "extract", reason: reason))
        #expect(frames.ended == 1)
    }

    @Test("a picture the walk does not reach stops nothing, though its frame time is not the one probe gives")
    func ignoresPictureNotReached() throws {
        // Given
        let late: [Double] = (0..<80).map { index in index == 12 ? 0.49 : Double(index) / 25 }
        let frames = try FakeFrames(size: size, probedTimes: times, extractedTimes: late, pictures: greys)
        let sut = source(frames)

        // When
        let levels = try {
            let walk = try sut.pictures(atFrames: Array(0...79))

            return try (0..<8).map { _ in try level(of: walk.next()) }
        }()

        // Then
        #expect(levels == Array(0..<8))
        #expect(frames.ended == 1)
    }

    @Test("an extract that fails stops the walk with all it printed, however long, and nothing left running")
    func stopsOnExtractFailure() throws {
        // Given
        let message = String(repeating: "the decoder refuses the clip", count: 10_000)
        let frames = try FakeFrames(size: size, probedTimes: times, pictures: greys, failure: message)
        let sut = source(frames)

        // When
        let error = #expect(throws: FramesError.self) {
            let walk = try sut.pictures(atFrames: Array(0...79))
            _ = try walk.next()
        }

        // Then
        #expect(error == .failed(command: "extract", reason: message))
        #expect(frames.ended == 1)
    }

    // MARK: - Private
    private func source(
        _ frames: FakeFrames,
        colorSpace: String? = nil
    ) -> ExtractedPictureSource {
        ExtractedPictureSource(
            runner: FramesRunner(executable: frames.executable, globalOptions: []),
            media: .file("/media/clip.mp4"),
            frameTimes: times,
            colorSpace: colorSpace
        )
    }

    // Each frame's picture, of one grey whose 8-bit level is the frame's index, which `level(of:)` reads back.
    private var greys: [CGImage] {
        (0..<80).map { index in FakeFrames.flat(index, size: size) }
    }

    private func level(of picture: GreyImage) -> Int {
        Int((picture.value(x: 0, y: 0) * 255).rounded())
    }

    // A box with a pattern that does not repeat, 8 pixels further right on each frame.
    private func box(at index: Int) -> Rectangle {
        Rectangle(x: 80 + Double(index) * 8, y: 120, width: 96, height: 96)
    }

    // The box of frame `index` over a still background, or the background alone where `index` is nil.
    private func drawBox(
        on canvas: Canvas,
        at index: Int?
    ) {
        canvas.fill(red: 90, green: 110, blue: 130)
        guard let index else { return }
        let box = box(at: index)
        canvas.fill(box, red: 240, green: 200, blue: 40)
        for row in 0..<4 {
            for column in 0..<4 where 0b1011_0110_0101_1100 >> (row * 4 + column) & 1 == 1 {
                let square = Rectangle(x: box.x + Double(column) * 24, y: box.y + Double(row) * 24, width: 24, height: 24)
                canvas.fill(square, red: 20, green: 20, blue: 20)
            }
        }
    }
}
