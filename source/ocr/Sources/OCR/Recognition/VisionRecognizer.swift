//
//  VisionRecognizer.swift
//  OCR
//
//  Created by JSilver on 11/16/26.
//

import CoreGraphics
import Foundation
import Vision

// Vision's accurate text recognition on an analysis picture, in the recognition languages given, or in the language
// Vision detects without them. Every other setting that changes what is recognised is fixed, so the same picture gives
// the same lines. Vision's accurate line box reaches below the text by up to a third of the text's height, so each is
// cut to the ink inside it.
struct VisionRecognizer: Sendable {
    // MARK: - Property
    // Vision's identifiers of the languages asked for, empty where Vision detects the language.
    private let identifiers: [String]
    private let detectsLanguage: Bool
    private let scanner = InkScanner()

    // MARK: - Initializer
    // A tag Vision has no model for stops here, before any picture is read.
    init(languages: [LanguageTag]?) throws {
        self.identifiers = try languages.map(Self.identifiers) ?? []
        self.detectsLanguage = languages == nil
    }

    // MARK: - Public
    // The lines of a picture in media pixels, its pixels divided by `scale`, the pixels per media pixel it was drawn
    // at, in the order Vision gives them.
    func lines(
        in picture: Picture,
        scale: Double
    ) throws -> [RecognisedLine] {
        guard let image = picture.image() else { throw RecognitionFailure.unreadablePicture }

        let request = Self.request()
        request.recognitionLanguages = identifiers
        request.automaticallyDetectsLanguage = detectsLanguage
        request.usesLanguageCorrection = true
        request.customWords = []
        request.minimumTextHeight = 0
        try VNImageRequestHandler(cgImage: image).perform([request])

        return (request.results ?? []).compactMap { line(from: $0, in: picture, scale: scale) }
    }

    // MARK: - Private
    // A request at the revision and level every recognition runs at, which fix the languages Vision supports.
    private static func request() -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = .accurate

        return request
    }

    // Vision's identifiers for the tags, matched ignoring case as BCP 47 compares tags.
    private static func identifiers(of languages: [LanguageTag]) throws -> [String] {
        let supported = try request().supportedRecognitionLanguages()

        return try languages.map { language in
            guard let identifier = supported.first(where: { $0.lowercased() == language.text.lowercased() }) else {
                throw RecognizeError.unsupportedLanguage(tag: language.text, supported: supported)
            }

            return identifier
        }
    }

    private func line(
        from observation: VNRecognizedTextObservation,
        in picture: Picture,
        scale: Double
    ) -> RecognisedLine? {
        guard let text = observation.topCandidates(1).first?.string else { return nil }
        let box = Rectangle(normalizedRect: observation.boundingBox, width: picture.width, height: picture.height)

        return RecognisedLine(text: text, rectangle: scanner.fitted(box, in: picture).divided(by: scale))
    }
}
