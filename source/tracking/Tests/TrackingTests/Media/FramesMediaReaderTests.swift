//
//  FramesMediaReaderTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import Testing
import ToolSupport
@testable import Tracking

@Suite("FramesMediaReader Tests")
struct FramesMediaReaderTests {
    // MARK: - Property
    private let size = Size(width: 640, height: 360)
    private let times = (0..<10).map { Double($0) / 25 }

    // MARK: - Initializer
    // MARK: - Test
    @Test("a video's frame times, picture and duration are those frames probe --frames --json gives")
    func readsVideoFrames() throws {
        // Given
        let frames = try FakeFrames(size: size, probedTimes: times, pictures: [])
        let sut = reader(frames)

        // When
        let medium = try sut.frames(of: .file("/media/clip.mp4"))

        // Then
        #expect(medium == MediumFrames(frameTimes: times, picture: Rectangle(x: 0, y: 0, width: 640, height: 360), duration: 0.4))
        #expect(frames.commands == [["probe", "/media/clip.mp4", "--frames", "--json"]])
    }

    @Test("an image sequence is probed at its rate, and lasts its frame count over its rate")
    func readsImageSequenceFrames() throws {
        // Given
        let frames = try FakeFrames(size: size, probedTimes: [0, 0.5, 1], pictures: [])
        let sut = reader(frames)

        // When
        let medium = try sut.frames(of: .imageSequence(directory: "/media/frames", fps: 2))

        // Then
        #expect(medium.duration == 1.5)
        #expect(frames.commands == [["probe", "/media/frames", "--fps", "2", "--frames", "--json"]])
    }

    @Test(
        "a medium with no frames to track stops, naming what it is",
        arguments: [("image", "a still"), ("page", "a still"), ("audio", "sound")]
    )
    func stopsOnStill(kind: String, name: String) throws {
        // Given
        let frames = try FakeFrames(size: size, probedTimes: [0], pictures: [], kind: kind)
        let sut = reader(frames)

        // When
        let error = #expect(throws: TrackError.self) { try sut.frames(of: .file("/media/card.png")) }

        // Then
        #expect(error == .notVideo(file: "/media/card.png", kind: name))
    }

    @Test("the reporter tracks a target through frames over the frames from --at back to --to, a sample on each")
    func reportsThroughFrames() throws {
        // Given
        let pictures = (0..<10).map { index in
            FakeFrames.picture(size: size) { canvas in
                canvas.fill(red: 90, green: 110, blue: 130)
                canvas.fill(box(at: index), red: 240, green: 200, blue: 40)
                canvas.fill(Rectangle(x: box(at: index).x, y: 120, width: 48, height: 48), red: 20, green: 20, blue: 20)
                canvas.fill(Rectangle(x: box(at: index).x + 48, y: 168, width: 48, height: 48), red: 20, green: 20, blue: 20)
            }
        }
        let frames = try FakeFrames(size: size, probedTimes: times, pictures: pictures)
        let media = try TemporaryDirectory()
        let file = media.file("clip.mp4")
        let sut = TrackReporter(reader: reader(frames))

        // When
        let report = try sut.report(of: file, target: .area("[128, 120, 96, 96]"), at: times[6], to: times[2])

        // Then
        #expect(report.time == times[6])
        #expect(report.samples.map(\.time) == Array(times[2...6]))
        #expect(report.samples.map(\.position.x).map { ($0 * 1000).rounded() / 1000 } == [128, 140, 152, 164, 176])
        #expect(frames.extracts == [6...6, 2...6])
        #expect(frames.ended == 2)
    }

    // MARK: - Private
    private func reader(_ frames: FakeFrames) -> FramesMediaReader {
        FramesMediaReader(runner: FramesRunner(executable: frames.executable, globalOptions: []))
    }

    // A box 12 pixels further right on each frame.
    private func box(at index: Int) -> Rectangle {
        Rectangle(x: 56 + Double(index) * 12, y: 120, width: 96, height: 96)
    }
}
