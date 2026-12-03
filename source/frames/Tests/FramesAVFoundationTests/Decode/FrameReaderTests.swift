//
//  FrameReaderTests.swift
//  FramesAVFoundationTests
//
//  Created by JSilver on 12/2/26.
//

import AVFoundation
import Foundation
import Frames
@testable import FramesAVFoundation
import FramesTestMedia
import Testing

// A reader giving each frame the picture presented at its time, and failing a frame it is given no such picture for
// (FRAMES-21 Rules). The frame times a reader is given are its video's; a frame whose time falls where the file
// presents no sample, read forward from the frame before it, stands for a frame AVAssetReader skips. Serialized, so that the tests running at once read far
// fewer files with AVFoundation than the 64 at once at which its reads stop finishing (FRAMES-21 Notes).
@Suite("FrameReader Tests", .serialized, .ownThread)
struct FrameReaderTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("frames read forward from the frame a reader is opened at give the pictures presented at their times")
    func readsFramesPresented() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let sut = try await Self.reader(of: movie, frames: Self.thirtieths(0..<12), start: 2)

        // When
        let codes = try [2, 3, 5, 9].map { try code(in: try sut.read(frame: $0, path: movie)) }

        // Then
        #expect(codes == [2, 3, 5, 9])
        #expect(sut.frame?.index == 9)
    }

    @Test("a frame read forward with no picture after the frame before it and by its time fails to decode")
    func failsFrameNotGiven() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let frames = Self.thirtieths(0..<2) + [CMTime(value: 3, timescale: 60)] + Self.thirtieths(2..<12)
        let sut = try await Self.reader(of: movie, frames: frames, start: 0)

        // When
        let read = try (0..<2).map { try code(in: try sut.read(frame: $0, path: movie)) }

        // Then
        #expect(read == [0, 1])
        #expect(throws: DecoderError.unreadable(file: movie)) { try sut.read(frame: 2, path: movie) }
    }

    @Test("a frame of samples presented at one time gives the picture of the sample presented last")
    func readsLastSampleOfOneTime() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let written = try await Self.movie(in: directory, reordersFrames: false)
        let movie = directory.file("same.mov")
        try await MovieRetimer(presentingSample: 6).retime(written, to: movie)
        let frames = try #require(try VideoReader(path: movie)).frames
        let sut = try await Self.reader(of: movie, frames: frames, start: 0)

        // When
        let codes = try frames.indices.map { try code(in: try sut.read(frame: $0, path: movie)) }

        // Then
        #expect(codes == [0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11])
    }

    // MARK: - Private
    // A movie of twelve frames at thirtieths of a second, each drawn with its index.
    private static func movie(
        in directory: TemporaryDirectory,
        reordersFrames: Bool = true
    ) async throws -> String {
        let movie = directory.file("code.mp4")
        let times = (0..<12).map { Double($0) / 30 }
        let writer = MovieWriter(
            size: Size(width: 64, height: 48),
            frameTimes: times,
            end: 12.0 / 30,
            reordersFrames: reordersFrames
        )
        try await writer.write(to: movie) { canvas, index in
            canvas.fill(red: 40, green: 90, blue: 200)
            canvas.drawCode(index)
        }

        return movie
    }

    private static func reader(
        of movie: String,
        frames: [CMTime],
        start: Int
    ) async throws -> FrameReader {
        let video = try #require(try VideoReader(path: movie))
        let asset = AVURLAsset(url: URL(fileURLWithPath: movie))
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)

        return try FrameReader(
            asset: asset,
            track: track,
            pixelFormat: video.decodedFormat.pixelFormat,
            frames: frames,
            start: start,
            path: movie
        )
    }

    private static func thirtieths(_ indices: Range<Int>) -> [CMTime] {
        indices.map { CMTime(value: CMTimeValue($0), timescale: 30) }
    }

    // The number a picture of the code movie is drawn with, its four bits left to right along the top, read from the
    // luma of its 8-bit Y'CbCr.
    private func code(in buffer: CVImageBuffer) throws -> Int {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 0))
        let luma = base.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)

        return (0..<4).reduce(0) { value, bit in
            luma[8 * bytesPerRow + bit * 16 + 8] > 128 ? value | 1 << bit : value
        }
    }
}
