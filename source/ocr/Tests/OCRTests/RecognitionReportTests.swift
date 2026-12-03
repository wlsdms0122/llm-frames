//
//  RecognitionReportTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import Testing
import ToolSupport

@testable import OCR

@Suite("RecognitionReport Tests")
struct RecognitionReportTests {
    // MARK: - Property
    private let size = Size(width: 400, height: 300)
    private let first = RecognisedLine(text: "First", rectangle: Rectangle(x: 10, y: 20, width: 100, height: 30))
    private let second = RecognisedLine(text: "Second", rectangle: Rectangle(x: 10, y: 100, width: 120.4, height: 30))

    // MARK: - Initializer
    // MARK: - Test
    @Test("the machine output is size, languages and frames, with no version key")
    func writesMachineOutput() {
        // Given
        let sut = RecognitionReport(
            size: size,
            languages: ["ko-KR", "en-US"].compactMap(LanguageTag.init),
            frames: [RecognisedFrame(time: 0, lines: [first])]
        )

        // When
        let written = JSONWriter().write(sut.machineOutput)

        // Then
        #expect(written == """
            {
              "size": [400, 300],
              "languages": ["ko-KR", "en-US"],
              "frames": [
                {
                  "time": 0,
                  "lines": [
                    {
                      "text": "First",
                      "rect": [10, 20, 100, 30]
                    }
                  ]
                }
              ]
            }

            """)
    }

    @Test("the machine output writes a line's rectangle and a time to the nearest millionth, without Vision's noise")
    func roundsNumbers() {
        // Given
        let noisy = RecognisedLine(
            text: "Send",
            rectangle: Rectangle(x: 93.99999999268294, y: 187.99999997439016, width: 128, height: 42.000000000000014)
        )
        let sut = RecognitionReport(size: size, languages: nil, frames: [RecognisedFrame(time: 0.30000000004, lines: [noisy])])

        // When
        let written = JSONWriter().write(sut.machineOutput)

        // Then
        #expect(written.contains(#""rect": [94, 188, 128, 42]"#))
        #expect(written.contains(#""time": 0.3,"#))
        #expect(written.contains(#""languages": null"#))
    }

    @Test("the text gives the size, then each line, and each frame of a range under its media time")
    func writesText() {
        // Given
        let single = RecognitionReport(size: size, languages: nil, frames: [RecognisedFrame(time: 0.5, lines: [first, second])])
        let range = RecognitionReport(
            size: size,
            languages: nil,
            frames: [RecognisedFrame(time: 0.25, lines: [first]), RecognisedFrame(time: 0.75, lines: [first, second])]
        )

        // When
        let singleText = single.text
        let rangeText = range.text

        // Then
        #expect(singleText.split(separator: "\n") == [
            "size 400x300",
            "[10, 20, 100, 30]  First",
            "[10, 100, 120, 30]  Second"
        ])
        #expect(rangeText.split(separator: "\n") == [
            "size 400x300",
            "time 0.25",
            "[10, 20, 100, 30]  First",
            "time 0.75",
            "[10, 20, 100, 30]  First",
            "[10, 100, 120, 30]  Second"
        ])
    }

    // MARK: - Private
}
