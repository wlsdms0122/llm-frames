//
//  AnalysisPixels.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

import Foundation

// The bytes of an analysis picture as its PNG holds them and `extract`'s stream writes them (FRAMES-23 The picture
// stream): `width` by `height` pixels of sRGB RGBA at 8 bits a channel with straight alpha, rows top first and packed,
// `width × 4` bytes a row.
package struct AnalysisPixels: Equatable, Sendable {
    // MARK: - Property
    package let width: Int
    package let height: Int
    package let bytes: Data

    // MARK: - Initializer
    package init(
        width: Int,
        height: Int,
        bytes: Data
    ) {
        precondition(bytes.count == width * height * 4, "\(width)x\(height) RGBA takes \(width * height * 4) bytes")

        self.width = width
        self.height = height
        self.bytes = bytes
    }

    // MARK: - Public
    // MARK: - Private
}
