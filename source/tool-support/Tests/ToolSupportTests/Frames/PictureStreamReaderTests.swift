//
//  PictureStreamReaderTests.swift
//  ToolSupportTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import Testing
@testable import ToolSupport

@Suite("PictureStreamReader Tests")
struct PictureStreamReaderTests {
    // MARK: - Property
    private let pixels: [UInt8] = [255, 0, 0, 255, 0, 255, 0, 128, 0, 0, 255, 0]

    // MARK: - Initializer
    // MARK: - Test
    @Test("pictures follow one another, each header's comments on any line between P7 and ENDHDR, to the stream's end")
    func readsPictures() throws {
        // Given
        let first = "P7\nWIDTH 3\nHEIGHT 1\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\n# time 0.04\n# scale 1\nENDHDR\n"
        let second = "P7\n# scale 2.5\nWIDTH 1\n# a note\nHEIGHT 3\nDEPTH 4\n# time 1.5\nMAXVAL 255\n"
            + "TUPLTYPE RGB_ALPHA\nENDHDR\n"
        let pipe = stream(Data(first.utf8) + Data(pixels) + Data(second.utf8) + Data(pixels.reversed()))
        let sut = PictureStreamReader(descriptor: pipe.fileHandleForReading.fileDescriptor)

        // When
        let pictures = try [sut.next(), sut.next(), sut.next()]

        // Then
        #expect(pictures.map { $0?.width } == [3, 1, nil])
        #expect(pictures.map { $0?.height } == [1, 3, nil])
        #expect(pictures.map { $0?.time } == [0.04, 1.5, nil])
        #expect(pictures.map { $0?.scale } == [1, 2.5, nil])
        #expect(pictures.map { $0?.pixels } == [Data(pixels), Data(pixels.reversed()), nil])
    }

    @Test(
        "a stream that is not one of 8-bit RGB with alpha, or ends inside a picture, stops",
        arguments: [
            ("P6\n3 1\n255\n", "a picture begins with \"P6\", not P7"),
            ("P7\nWIDTH 3\nHEIGHT 1\nDEPTH 3\nMAXVAL 255\nTUPLTYPE RGB\n# time 0\n# scale 1\nENDHDR\n",
             "a picture that is not DEPTH 4, MAXVAL 255 and TUPLTYPE RGB_ALPHA"),
            ("P7\nWIDTH 3\nHEIGHT 1\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n", "a picture without its # time"),
            ("P7\nWIDTH 3\nHEIGHT 1\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\n# time 0\nENDHDR\n",
             "a picture without its # scale above 0"),
            ("P7\nWIDTH 3\nHEIGHT 1\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\n# time 0\n# scale 1\nENDHDR\n"
                + "\u{0}\u{0}",
             "the stream ends inside the pixels of a picture"),
            ("P7\nWIDTH 3\nHEIGHT 1\n", "a header that ends before ENDHDR"),
            ("P7\nWIDTH 3", "a header line that ends before its line feed")
        ]
    )
    func stopsOnMalformedStream(text: String, reason: String) throws {
        // Given
        let pipe = stream(Data(text.utf8))
        let sut = PictureStreamReader(descriptor: pipe.fileHandleForReading.fileDescriptor)

        // When
        let error = #expect(throws: FramesError.self) { try sut.next() }

        // Then
        #expect(error == .malformedStream(reason: reason))
    }

    // MARK: - Private
    // A pipe that holds `data` and then ends.
    private func stream(_ data: Data) -> Pipe {
        let pipe = Pipe()
        let writer = pipe.fileHandleForWriting
        Thread {
            writer.write(data)
            try? writer.close()
        }.start()

        return pipe
    }
}
