//
//  PictureReaderTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation
import Testing
import ToolSupport

@testable import OCR

@Suite("PictureReader Tests")
struct PictureReaderTests {
    // MARK: - Property
    private let maker = PictureMaker()

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a picture of the stream is read as the PNG of the same picture is, its colour over black",
        arguments: [([1, 0.5, 0, 1], [255, 128, 0]), ([1, 0.5, 0, 0.5], [128, 64, 0])]
    )
    func readsStreamAsPNG(background: [CGFloat], corner expected: [Int]) throws {
        // Given
        let pixels = maker.premultiplied(
            width: 320,
            height: 120,
            background: background,
            texts: [("Total 12", 40, CGPoint(x: 20, y: 80))]
        )
        let png = try maker.png(of: pixels, width: 320, height: 120)
        let pipe = Pipe()
        let writer = pipe.fileHandleForWriting
        let data = maker.pam(of: pixels, width: 320, height: 120)
        Thread {
            writer.write(data)
            try? writer.close()
        }.start()
        let picture = try #require(try PictureStreamReader(descriptor: pipe.fileHandleForReading.fileDescriptor).next())
        let sut = PictureReader()

        // When
        let fromStream = try #require(picture.image().flatMap(sut.picture(of:)))
        let fromPNG = try #require(sut.picture(of: png))

        // Then
        #expect(fromStream.width == fromPNG.width && fromStream.height == fromPNG.height)
        #expect(fromStream.pixels == fromPNG.pixels)
        let corner = fromStream.pixels.prefix(3).map(Int.init)
        #expect(zip(corner, expected).allSatisfy { abs($0 - $1) <= 1 }, "\(corner)")
    }

    // MARK: - Private
}
