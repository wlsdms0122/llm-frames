//
//  PictureMaker.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

@testable import OCR

// Makes pictures in code: a picture of colours given per pixel, and a picture with text drawn on it, as a PNG and as a
// picture of the stream.
struct PictureMaker {
    // MARK: - Property
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // A picture of `width` by `height` whose pixel at column x and row y has the colour `color` gives.
    func picture(
        width: Int,
        height: Int,
        color: (Int, Int) -> [Int]
    ) -> Picture {
        var pixels = Data(count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                for (component, value) in (color(x, y) + [255]).enumerated() {
                    pixels[(y * width + x) * 4 + component] = UInt8(value)
                }
            }
        }

        return Picture(width: width, height: height, bytesPerRow: width * 4, pixels: pixels)
    }

    // The pixels of a picture of `width` by `height` filled with `background`, an sRGB colour with alpha, with each
    // text drawn in black Helvetica of its size with its baseline's left end at its point, in pixels from the top
    // left: red, green, blue and alpha at 8 bits, rows from the top, the colour premultiplied, as an analysis picture
    // holds them.
    func premultiplied(
        width: Int,
        height: Int,
        background: [CGFloat],
        texts: [(String, CGFloat, CGPoint)]
    ) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { pixels in
            let context = CGContext(
                data: pixels.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: Self.colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.setFillColor(CGColor(colorSpace: Self.colorSpace, components: background)!)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for (text, size, point) in texts {
                let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
                let attributes: [NSAttributedString.Key: Any] = [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
                ]
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
                context.textPosition = CGPoint(x: point.x, y: CGFloat(height) - point.y)
                CTLineDraw(line, context)
            }
        }

        return pixels
    }

    // The picture of `premultiplied` pixels written as a PNG by Image I/O and read back by it, as frames writes a
    // picture's PNG and a program reads it.
    func png(
        of premultiplied: [UInt8],
        width: Int,
        height: Int
    ) throws -> CGImage {
        let provider = CGDataProvider(data: Data(premultiplied) as CFData)!
        let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: Self.colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
        let file = NSMutableData()
        let type = UTType.png.identifier as CFString
        let destination = CGImageDestinationCreateWithData(file as CFMutableData, type, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        guard
            CGImageDestinationFinalize(destination),
            let source = CGImageSourceCreateWithData(file as CFData, nil),
            let read = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw CocoaError(.fileReadCorruptFile)
        }

        return read
    }

    // The picture of `premultiplied` pixels as a PAM image of the picture stream `extract -` writes, under its header
    // with `time` and `scale`, its colour c of alpha a made straight as c × 255 / a rounded to the nearest whole
    // number, halves up, and 0 where a is 0.
    func pam(
        of premultiplied: [UInt8],
        width: Int,
        height: Int,
        time: Double = 0,
        scale: Double = 1
    ) -> Data {
        let straight = (0..<premultiplied.count).map { index -> UInt8 in
            let alpha = Int(premultiplied[index - index % 4 + 3])
            guard index % 4 != 3 else { return UInt8(alpha) }
            guard alpha > 0 else { return 0 }

            return UInt8((2 * Int(premultiplied[index]) * 255 + alpha) / (2 * alpha))
        }
        let header = "P7\nWIDTH \(width)\nHEIGHT \(height)\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\n"
            + "# time \(time)\n# scale \(scale)\nENDHDR\n"

        return Data(header.utf8) + Data(straight)
    }

    // A picture as `premultiplied` makes it, written as a PNG and read back.
    func png(
        width: Int,
        height: Int,
        background: [CGFloat],
        texts: [(String, CGFloat, CGPoint)]
    ) throws -> CGImage {
        let pixels = premultiplied(width: width, height: height, background: background, texts: texts)

        return try png(of: pixels, width: width, height: height)
    }

    // MARK: - Private
}
