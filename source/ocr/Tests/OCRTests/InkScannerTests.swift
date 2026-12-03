//
//  InkScannerTests.swift
//  OCRTests
//
//  Created by JSilver on 11/17/26.
//

import Foundation
import Testing

@testable import OCR

@Suite("InkScanner Tests")
struct InkScannerTests {
    // MARK: - Property
    // A 40 by 30 picture whose ink fills columns 10 to 30 of rows 8 to 18, and a line box over it reaching below.
    private let inkRows = 8..<18
    private let box = Rectangle(x: 6, y: 7, width: 28, height: 20)
    private let maker = PictureMaker()

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a line box is cut to its rows of ink, keeping its width",
        arguments: [
            ([242, 244, 246], [0, 0, 0]),
            ([28, 28, 30], [255, 255, 255]),
            ([0, 160, 0], [160, 0, 0])
        ]
    )
    func cutsToInk(
        background: [Int],
        ink: [Int]
    ) {
        // Given
        let picture = bitmap(background: background) { _, y in inkRows.contains(y) ? ink : nil }
        let sut = InkScanner()

        // When
        let fitted = sut.fitted(box, in: picture)

        // Then
        #expect(fitted == Rectangle(x: 6, y: 8, width: 28, height: 10))
    }

    @Test("a row is ink only when it differs from the background by more than half the most any pixel does")
    func leavesFaintRows() {
        // Given
        let picture = bitmap(background: [255, 255, 255]) { _, y in
            switch y {
            case 7:
                [128, 128, 128]

            case inkRows:
                [0, 0, 0]

            case 18:
                [126, 126, 126]

            default:
                nil
            }
        }
        let sut = InkScanner()

        // When
        let fitted = sut.fitted(box, in: picture)

        // Then
        #expect(fitted == Rectangle(x: 6, y: 8, width: 28, height: 11))
    }

    @Test("a line box over no ink is kept as it is")
    func keepsBoxWithoutInk() {
        // Given
        let picture = bitmap(background: [255, 255, 255]) { _, _ in nil }
        let sut = InkScanner()

        // When
        let fitted = sut.fitted(box, in: picture)

        // Then
        #expect(fitted == box)
    }

    @Test("a line box reaching past the picture is scanned only where the picture is")
    func scansInsidePicture() {
        // Given
        let picture = bitmap(background: [255, 255, 255]) { _, y in inkRows.contains(y) ? [0, 0, 0] : nil }
        let outside = Rectangle(x: -10, y: 4, width: 70, height: 40)
        let sut = InkScanner()

        // When
        let fitted = sut.fitted(outside, in: picture)

        // Then
        #expect(fitted == Rectangle(x: -10, y: 8, width: 70, height: 10))
    }

    // MARK: - Private
    // A 40 by 30 picture of `background`, with the colour `ink` gives in columns 10 to 30 where it gives one.
    private func bitmap(
        background: [Int],
        ink: (Int, Int) -> [Int]?
    ) -> Picture {
        maker.picture(width: 40, height: 30) { x, y in
            (10..<30).contains(x) ? ink(x, y) ?? background : background
        }
    }
}
