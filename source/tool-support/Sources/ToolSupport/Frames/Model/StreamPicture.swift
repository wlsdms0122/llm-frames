//
//  StreamPicture.swift
//  ToolSupport
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation

// A picture of frames' picture stream (FRAMES-23 The picture stream): the media time of its frame, the run's pixels
// per media pixel, and its pixels, rows from the top, each pixel red, green, blue and alpha at 8 bits in sRGB with
// straight alpha, as the PNG of the frame holds them.
public struct StreamPicture: Sendable {
    // MARK: - Property
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    let width: Int
    let height: Int
    public let time: Double
    public let scale: Double
    let pixels: Data

    // MARK: - Initializer
    init(
        width: Int,
        height: Int,
        time: Double,
        scale: Double,
        pixels: Data
    ) {
        self.width = width
        self.height = height
        self.time = time
        self.scale = scale
        self.pixels = pixels
    }

    // MARK: - Public
    // The picture as Image I/O reads the PNG of the frame, an sRGB image of 8-bit components with straight alpha, so
    // what is drawn of it is what was drawn of the PNG. Nil where Core Graphics refuses its layout.
    public func image() -> CGImage? {
        guard let provider = CGDataProvider(data: pixels as CFData) else { return nil }

        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: Self.colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    // MARK: - Private
}
