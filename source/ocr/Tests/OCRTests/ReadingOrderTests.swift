//
//  ReadingOrderTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import Testing

@testable import OCR

@Suite("ReadingOrder Tests")
struct ReadingOrderTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("lines come top to bottom by row and left to right within a row")
    func ordersByRow() {
        // Given
        let lines = [
            line("Below", x: 0, y: 200, height: 30),
            line("Right", x: 200, y: 22, height: 30),
            line("First", x: 10, y: 20, height: 30)
        ]
        let sut = ReadingOrder()

        // When
        let sorted = sut.sorted(lines)

        // Then
        #expect(sorted.map(\.text) == ["First", "Right", "Below"])
    }

    @Test("lines whose centres lie within half the shorter one's height are one row, and a chain of them is one row")
    func chainsRows() {
        // Given
        let lines = [
            line("C", x: 300, y: 28, height: 20),
            line("Near", x: 0, y: 140, height: 20),
            line("B", x: 200, y: 19, height: 20),
            line("A", x: 100, y: 10, height: 20),
            line("Apart", x: 0, y: 39, height: 20)
        ]
        let sut = ReadingOrder()

        // When
        let sorted = sut.sorted(lines)

        // Then
        #expect(sorted.map(\.text) == ["A", "B", "C", "Apart", "Near"])
    }

    @Test("lines at one centre and one left edge keep the order Vision gave them")
    func keepsTies() {
        // Given
        let lines = [line("One", x: 0, y: 0, height: 10), line("Two", x: 0, y: 0, height: 10)]
        let sut = ReadingOrder()

        // When
        let sorted = sut.sorted(lines)

        // Then
        #expect(sorted.map(\.text) == ["One", "Two"])
    }

    // MARK: - Private
    private func line(
        _ text: String,
        x: Double,
        y: Double,
        height: Double
    ) -> RecognisedLine {
        RecognisedLine(text: text, rectangle: Rectangle(x: x, y: y, width: 50, height: height))
    }
}
