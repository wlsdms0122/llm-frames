//
//  PictureStreamTests.swift
//  FramesTests
//
//  Created by JSilver on 11/28/26.
//

import Darwin
import Foundation
import FramesTestMedia
import Testing

@testable import Frames

@Suite("PictureStream Tests")
struct PictureStreamTests {
    // MARK: - Property
    private let first = AnalysisPixels(width: 2, height: 1, bytes: Data([255, 0, 0, 255, 128, 64, 0, 128]))
    private let second = AnalysisPixels(width: 1, height: 2, bytes: Data([0, 0, 255, 255, 0, 0, 0, 0]))

    // MARK: - Initializer

    // MARK: - Test
    @Test("each picture is a PAM image whose header carries its time to the microsecond and the scale, with nothing between two")
    func writesImages() throws {
        // Given
        let directory = try TemporaryDirectory()
        let path = directory.file("stream.pam")
        #expect(FileManager.default.createFile(atPath: path, contents: nil))
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        let sut = PictureStream(descriptor: handle.fileDescriptor)

        // When
        let isFirstWritten = try sut.write(first, time: 1.0 / 30, scale: 4)
        let isSecondWritten = try sut.write(second, time: 0.000_01, scale: 0.5)
        try handle.close()

        // Then
        let expected = header(width: 2, height: 1, time: "0.033333", scale: "4") + first.bytes
            + header(width: 1, height: 2, time: "0.00001", scale: "0.5") + second.bytes
        #expect(isFirstWritten && isSecondWritten)
        #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == expected)
        let images = try PAMReader.images(at: path)
        #expect(images.map(\.pixels) == [first.bytes, second.bytes])
        #expect(images.map { $0.comment("time") } == ["0.033333", "0.00001"])
    }

    @Test("a write to a pipe whose reader has closed it gives false, without the signal ending the process")
    func endsAtClosedPipe() throws {
        // Given
        var ends: [Int32] = [0, 0]
        #expect(pipe(&ends) == 0)
        close(ends[0])
        defer { close(ends[1]) }
        let sut = PictureStream(descriptor: ends[1])

        // When
        let isWritten = try sut.write(first, time: 0, scale: 1)

        // Then
        #expect(!isWritten)
    }

    @Test("a write to a descriptor that takes none stops, naming standard output")
    func refusesUnwritableDescriptor() throws {
        // Given
        let directory = try TemporaryDirectory()
        let path = directory.file("read-only.pam")
        #expect(FileManager.default.createFile(atPath: path, contents: nil))
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        let sut = PictureStream(descriptor: handle.fileDescriptor)

        // When
        #expect(throws: ExportError.unwritableStream(reason: String(cString: strerror(EBADF)))) {
            try sut.write(first, time: 0, scale: 1)
        }
    }

    // MARK: - Private
    private func header(
        width: Int,
        height: Int,
        time: String,
        scale: String
    ) -> Data {
        Data("""
            P7
            WIDTH \(width)
            HEIGHT \(height)
            DEPTH 4
            MAXVAL 255
            TUPLTYPE RGB_ALPHA
            # time \(time)
            # scale \(scale)
            ENDHDR

            """.utf8)
    }
}
