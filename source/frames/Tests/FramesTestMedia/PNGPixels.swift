//
//  PNGPixels.swift
//  FramesTestMedia
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation
import ImageIO

// The bytes an 8-bit PNG holds, as ImageIO decodes them without conversion: RGBA with the colour as straight alpha,
// rows top first and packed, a PNG without alpha given an alpha of 255.
package struct PNGPixels: Equatable, Sendable {
    // MARK: - Property
    package let width: Int
    package let height: Int
    package let bytes: Data

    // MARK: - Initializer
    package init(at path: String) throws {
        guard
            let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            image.bitsPerComponent == 8,
            let data = image.dataProvider?.data as Data?
        else {
            throw TestMediaError.unreadable("\(path) is not an 8-bit PNG ImageIO reads")
        }

        let channels = image.bitsPerPixel / 8
        let hasAlpha = image.alphaInfo == .last
        guard hasAlpha && channels == 4 || [.none, .noneSkipLast].contains(image.alphaInfo) else {
            throw TestMediaError.unreadable("\(path) holds its alpha as \(image.alphaInfo.rawValue)")
        }

        var bytes = Data(capacity: image.width * image.height * 4)
        for row in 0..<image.height {
            for column in 0..<image.width {
                let pixel = row * image.bytesPerRow + column * channels
                bytes.append(contentsOf: data[pixel..<pixel + 3])
                bytes.append(hasAlpha ? data[pixel + 3] : 255)
            }
        }

        self.width = image.width
        self.height = image.height
        self.bytes = bytes
    }

    // MARK: - Public
    // MARK: - Private
}
