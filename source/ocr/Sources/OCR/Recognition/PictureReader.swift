//
//  PictureReader.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation

// Reads an analysis picture of `frames extract`, an image in sRGB at 8 bits per channel that keeps alpha, the picture
// stream's as its PNG's, as the picture over black: its premultiplied colour alone, which is what Vision and the ink
// cut read, so a transparent part of a raster reads as black and dark text on it is not found. A page is written over
// white, so it is read over white.
struct PictureReader: Sendable {
    // MARK: - Property
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // Nil where Core Graphics cannot draw it.
    func picture(of image: CGImage) -> Picture? {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: Self.colorSpace,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else {
            return nil
        }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.interpolationQuality = .none
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(bounds)
        context.draw(image, in: bounds)
        guard let data = context.data else { return nil }

        return Picture(
            width: width,
            height: height,
            bytesPerRow: context.bytesPerRow,
            pixels: Data(bytes: data, count: context.bytesPerRow * height)
        )
    }

    // MARK: - Private
}
