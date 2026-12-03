//
//  ImageWriter.swift
//  FramesTestMedia
//
//  Created by JSilver on 11/16/26.
//

import CoreGraphics
import Foundation
import Frames
import ImageIO
import UniformTypeIdentifiers

// Writes an sRGB image of `size` drawn by a test, in the format its path names by its extension, with 8 or 16 bits
// per component, and with an alpha channel unless it is `opaque`.
package struct ImageWriter {
    // MARK: - Property
    private let size: Size
    private let bitsPerComponent: Int
    private let isOpaque: Bool

    // MARK: - Initializer
    package init(
        size: Size,
        bitsPerComponent: Int = 8,
        opaque isOpaque: Bool = false
    ) {
        self.size = size
        self.bitsPerComponent = bitsPerComponent
        self.isOpaque = isOpaque
    }

    // MARK: - Public
    package func write(
        to path: String,
        drawing: (Canvas) -> Void
    ) throws {
        let alpha = isOpaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast
        let bitmapInfo = bitsPerComponent == 16
            ? alpha.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
            : alpha.rawValue
        guard
            let context = CGContext(
                data: nil,
                width: Int(size.width),
                height: Int(size.height),
                bitsPerComponent: bitsPerComponent,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: bitmapInfo
            )
        else {
            throw TestMediaError.unwritable(path)
        }
        drawing(Canvas(context: context, size: size))

        guard
            let image = context.makeImage(),
            let destination = CGImageDestinationCreateWithURL(
                URL(fileURLWithPath: path) as CFURL,
                (UTType(filenameExtension: (path as NSString).pathExtension) ?? .png).identifier as CFString,
                1,
                nil
            )
        else {
            throw TestMediaError.unwritable(path)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw TestMediaError.unwritable(path) }
    }

    // MARK: - Private
}
