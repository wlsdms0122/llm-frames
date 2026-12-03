//
//  RecognitionReport.swift
//  OCR
//
//  Created by JSilver on 11/17/26.
//

// What `ocr/recognize` prints: the picture's size, the recognition languages asked for, nil where Vision detected
// them, and the lines recognised on each frame read, in media pixels, which a page of a PDF has in points. A still
// has one frame at time 0.
struct RecognitionReport: Equatable, Sendable {
    // MARK: - Property
    let size: Size
    let languages: [LanguageTag]?
    let frames: [RecognisedFrame]

    // MARK: - Initializer
    init(
        size: Size,
        languages: [LanguageTag]?,
        frames: [RecognisedFrame]
    ) {
        self.size = size
        self.languages = languages
        self.frames = frames
    }

    // MARK: - Public
    // MARK: - Private
}
