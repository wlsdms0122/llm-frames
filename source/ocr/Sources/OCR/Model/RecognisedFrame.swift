//
//  RecognisedFrame.swift
//  OCR
//
//  Created by JSilver on 11/17/26.
//

// The lines recognised on the frame shown at media time `time`, in reading order.
struct RecognisedFrame: Equatable, Sendable {
    // MARK: - Property
    let time: Double
    let lines: [RecognisedLine]

    // MARK: - Initializer
    init(
        time: Double,
        lines: [RecognisedLine]
    ) {
        self.time = time
        self.lines = lines
    }

    // MARK: - Public
    // MARK: - Private
}
