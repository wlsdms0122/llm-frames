//
//  RenderedPicture.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/17/26.
//

import CoreGraphics
import Foundation
import ImageIO

// A frame `render` wrote as a PNG, read back as opaque sRGB with 8 bits per component.
struct RenderedPicture {
    // MARK: - Property
    private let width: Int
    private let bytes: [UInt8]

    // MARK: - Initializer
    init(contentsOf path: String) throws {
        guard
            let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                )
            else {
                return false
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

            return true
        }
        guard isDrawn else { throw CocoaError(.fileReadCorruptFile) }

        self.width = width
        self.bytes = bytes
    }

    // MARK: - Public
    // The red, green and blue at `column`, `row` from the top left, from 0 to 255.
    func color(
        column: Int,
        row: Int
    ) -> (red: Double, green: Double, blue: Double) {
        let start = (row * width + column) * 4

        return (Double(bytes[start]), Double(bytes[start + 1]), Double(bytes[start + 2]))
    }

    // MARK: - Private
}
