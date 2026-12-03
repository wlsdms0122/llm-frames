//
//  MediumKind.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

// An image or a page of a PDF is a still, one picture at time 0. A video or an image sequence plays over
// [0, duration).
enum MediumKind: Equatable, Sendable {
    case still
    case timed(duration: Double)
}
