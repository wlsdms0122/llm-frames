//
//  StreamPictureTests.swift
//  ToolSupportTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ToolSupport

@Suite("StreamPicture Tests")
struct StreamPictureTests {
    // MARK: - Property
    private let width = 64
    private let height = 48

    // MARK: - Initializer
    // MARK: - Test
    @Test("a picture read from the stream draws the pixels the PNG of the same picture draws", arguments: [255, 128])
    func readsAsPNG(alpha: Int) throws {
        // Given
        let premultiplied = picture(alpha: alpha)
        let png = try decodedPNG(of: premultiplied)
        let pipe = Pipe()
        let writer = pipe.fileHandleForWriting
        let data = pam(of: premultiplied)
        Thread {
            writer.write(data)
            try? writer.close()
        }.start()
        let sut = try #require(try PictureStreamReader(descriptor: pipe.fileHandleForReading.fileDescriptor).next())

        // When
        let image = try #require(sut.image())

        // Then
        let fromStream = try #require(drawn(image))
        let fromPNG = try #require(drawn(png))
        #expect(fromStream == fromPNG)
        #expect(Set(stride(from: 0, to: fromStream.count, by: 4).map { fromStream[$0] }).count > 32)
    }

    // MARK: - Private
    // Premultiplied pixels of `alpha` throughout, whose colours run over every level up to it.
    private func picture(alpha: Int) -> [UInt8] {
        (0..<(width * height)).flatMap { index in
            let x = index % width
            let y = index / width

            let levels = alpha + 1
            let red: Int = (x * 37 + y * 11) % levels
            let green: Int = (x * 5 + y * 53) % levels
            let blue: Int = (x * y + 7) % levels

            return [UInt8(red), UInt8(green), UInt8(blue), UInt8(alpha)]
        }
    }

    // The picture as `extract -` writes it, its colour c of alpha a made straight as c × 255 / a rounded to the
    // nearest whole number, halves up, and 0 where a is 0.
    private func pam(of premultiplied: [UInt8]) -> Data {
        let header = "P7\nWIDTH \(width)\nHEIGHT \(height)\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\n"
            + "# time 0.5\n# scale 1\nENDHDR\n"
        let straight = (0..<premultiplied.count).map { index in
            let alpha = Int(premultiplied[index - index % 4 + 3])
            guard index % 4 != 3 else { return UInt8(alpha) }
            guard alpha > 0 else { return UInt8(0) }

            return UInt8((2 * Int(premultiplied[index]) * 255 + alpha) / (2 * alpha))
        }

        return Data(header.utf8) + Data(straight)
    }

    // The picture written as a PNG by Image I/O and read back by it, as frames writes a picture and a tool reads it.
    private func decodedPNG(of premultiplied: [UInt8]) throws -> CGImage {
        let provider = try #require(CGDataProvider(data: Data(premultiplied) as CFData))
        let image = try #require(
            CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
        let file = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(file as CFMutableData, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        let source = try #require(CGImageSourceCreateWithData(file as CFData, nil))

        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    // `image` drawn as it is into 8-bit sRGB with premultiplied colour, red, green, blue and alpha of each pixel.
    private func drawn(_ image: CGImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { pixels in
            guard
                let context = CGContext(
                    data: pixels.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else {
                return false
            }
            context.interpolationQuality = .none
            context.setBlendMode(.copy)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

            return true
        }

        return isDrawn ? pixels : nil
    }
}
