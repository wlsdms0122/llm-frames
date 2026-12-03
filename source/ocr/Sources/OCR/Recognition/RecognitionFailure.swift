//
//  RecognitionFailure.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

// Why a picture `frames extract` wrote could not be recognised, besides an error Vision gives.
enum RecognitionFailure: Error, Equatable, CustomStringConvertible, Sendable {
    case unreadablePicture

    // MARK: - Property
    var description: String {
        switch self {
        case .unreadablePicture:
            "the picture frames extract wrote cannot be read as an image and given to Vision"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
