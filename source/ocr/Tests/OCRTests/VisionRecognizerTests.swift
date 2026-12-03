//
//  VisionRecognizerTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import OCR

@Suite("VisionRecognizer Tests", .serialized)
struct VisionRecognizerTests {
    // MARK: - Property
    // How far a recognised rectangle's left and right may lie from the drawn glyphs, in media pixels.
    private let tolerance = 8.0
    private let maker = PictureMaker()

    // MARK: - Initializer
    // MARK: - Test
    @Test("a line drawn in a PNG is found with its text, its rectangle cut to its ink from cap height to baseline")
    func recognisesLine() throws {
        // Given
        let png = try maker.png(
            width: 640,
            height: 200,
            background: [1, 1, 1, 1],
            texts: [("HELLO WORLD", 48, CGPoint(x: 40, y: 120))]
        )
        let picture = try #require(PictureReader().picture(of: png))
        let sut = try VisionRecognizer(languages: ["en-US"].compactMap(LanguageTag.init))

        // When
        let lines = try sut.lines(in: picture, scale: 1)

        // Then
        let line = try #require(lines.first)
        #expect(lines.count == 1)
        #expect(line.text == "HELLO WORLD")
        #expect(abs(line.rectangle.x - 40) < tolerance)
        // Helvetica's capitals stand about 0.72 of the size above the baseline.
        #expect(abs(line.rectangle.y - (120 - 48 * 0.72)) < 2)
        #expect(abs(line.rectangle.y + line.rectangle.height - 120) < 2)
    }

    @Test("a picture drawn at a scale gives its lines divided by it")
    func dividesByScale() throws {
        // Given
        let png = try maker.png(
            width: 800,
            height: 400,
            background: [1, 1, 1, 1],
            texts: [("Total 42,000", 64, CGPoint(x: 80, y: 240))]
        )
        let picture = try #require(PictureReader().picture(of: png))
        let sut = try VisionRecognizer(languages: nil)

        // When
        let full = try sut.lines(in: picture, scale: 1)
        let quarter = try sut.lines(in: picture, scale: 4)

        // Then
        let line = try #require(full.first)
        let divided = try #require(quarter.first)
        #expect(divided.text == line.text)
        #expect(divided.rectangle == line.rectangle.divided(by: 4))
    }

    @Test("dark text on a transparent part of a raster is read over black and is not found")
    func readsOverBlack() throws {
        // Given
        let png = try maker.png(
            width: 640,
            height: 200,
            background: [1, 1, 1, 0],
            texts: [("HELLO WORLD", 48, CGPoint(x: 40, y: 120))]
        )
        let picture = try #require(PictureReader().picture(of: png))
        let sut = try VisionRecognizer(languages: nil)

        // When
        let lines = try sut.lines(in: picture, scale: 1)

        // Then
        #expect(picture.color(atX: 5, y: 5) == [0, 0, 0])
        #expect(lines.isEmpty)
    }

    @Test("a language Vision has no model for stops before any picture is read, naming it")
    func refusesLanguage() {
        // Given
        let languages = ["xx-YY"].compactMap(LanguageTag.init)

        // When
        let error = #expect(throws: RecognizeError.self) { try VisionRecognizer(languages: languages) }

        // Then
        #expect(error?.description.hasPrefix("--languages: Vision cannot recognise the language xx-YY. It recognises ") == true)
    }

    // MARK: - Private
}
