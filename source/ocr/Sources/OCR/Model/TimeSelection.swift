//
//  TimeSelection.swift
//  OCR
//
//  Created by JSilver on 11/17/26.
//

// The media times read: the start, one time (`--at`), or a range.
enum TimeSelection: Equatable, Sendable {
    case start
    case at(Double)
    case range(FrameRange)
}
