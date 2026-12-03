//
//  Picture.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation

// A picture read for recognition: sRGB at 8 bits per component, each pixel red, green, blue and an unused byte, rows
// from the top, which is how a picture over black is held once its alpha is dropped.
struct Picture: Sendable {
    // MARK: - Property
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    let width: Int
    let height: Int
    let bytesPerRow: Int
    let pixels: Data

    // MARK: - Initializer
    init(
        width: Int,
        height: Int,
        bytesPerRow: Int,
        pixels: Data
    ) {
        self.width = width
        self.height = height
        self.bytesPerRow = bytesPerRow
        self.pixels = pixels
    }

    // MARK: - Public
    // The red, green and blue components of the pixel at column `x` and row `y`.
    func color(
        atX x: Int,
        y: Int
    ) -> [Int] {
        let offset = y * bytesPerRow + x * 4

        return (0..<3).map { Int(pixels[pixels.startIndex + offset + $0]) }
    }

    // The picture as an image Vision takes, nil where Core Graphics refuses its layout.
    func image() -> CGImage? {
        guard let provider = CGDataProvider(data: pixels as CFData) else { return nil }

        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: Self.colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    // MARK: - Private
}
