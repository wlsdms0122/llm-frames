//
//  VideoReaderTests.swift
//  FramesAVFoundationTests
//
//  Created by JSilver on 12/4/26.
//

import CoreMedia
import Foundation
import Frames
@testable import FramesAVFoundation
import FramesTestMedia
import Testing

// A video's frames are the times its samples are presented at, samples presented at one time to the microsecond
// joined as one (FRAMES-3). Serialized, so that the tests running at once read far fewer files with AVFoundation than
// the 64 at once at which its reads stop finishing (FRAMES-21 Notes).
@Suite("VideoReader Tests", .serialized, .ownThread)
struct VideoReaderTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("samples presented within one microsecond are one frame, at the latest of their times")
    func joinsSamplesOfOneTime() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = directory.file("same.mp4")
        let times = (0..<6).map { Double($0) / 30 } + [5.0 / 30 + 1e-7] + (7..<12).map { Double($0) / 30 }
        try await MovieWriter(size: Size(width: 64, height: 48), frameTimes: times, timescale: 10_000_000, end: 0.4)
            .write(to: movie) { canvas, _ in canvas.fill(red: 40, green: 90, blue: 200) }

        // When
        let sut = try #require(try VideoReader(path: movie))

        // Then
        #expect(sut.frameTimes.map(\.timeTicks) == (0..<12).filter { $0 != 6 }.map { (Double($0) / 30).timeTicks })
        #expect(CMTimeCompare(sut.frames[5], CMTime(value: 1_666_668, timescale: 10_000_000)) == 0)
    }
}
