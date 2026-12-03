//
//  PAMImage.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation

// A picture as frames' picture stream holds it (FRAMES-23 The picture stream): a PAM image of 8-bit RGB with straight
// alpha, its colour from a premultiplied picture's colour c and alpha a as c × 255 / a rounded to the nearest whole
// number, halves up, and 0 where a is 0, under the header `extract -` writes, with the frame's time and a scale of 1.
struct PAMImage {
    // MARK: - Property
    let width: Int
    let height: Int
    let time: Double
    // Red, green, blue and alpha of each pixel, rows from the top, with straight alpha.
    let pixels: [UInt8]

    // The image as the stream holds it, its header then its pixels.
    var data: Data {
        let header = "P7\nWIDTH \(width)\nHEIGHT \(height)\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\n"
            + "# time \(time)\n# scale 1\nENDHDR\n"

        return Data(header.utf8) + Data(pixels)
    }

    // MARK: - Initializer
    // `premultiplied` holds red, green, blue and alpha of each pixel, rows from the top, with premultiplied colour.
    init(
        premultiplied: [UInt8],
        width: Int,
        height: Int,
        time: Double
    ) {
        self.width = width
        self.height = height
        self.time = time
        self.pixels = (0..<premultiplied.count).map { index in
            let alpha = Int(premultiplied[index - index % 4 + 3])
            guard index % 4 != 3 else { return UInt8(alpha) }
            guard alpha > 0 else { return 0 }

            return UInt8((2 * Int(premultiplied[index]) * 255 + alpha) / (2 * alpha))
        }
    }

    // `picture` drawn as it is into 8-bit sRGB with premultiplied colour.
    init(
        picture: CGImage,
        time: Double
    ) {
        let width = picture.width
        let height = picture.height
        var premultiplied = [UInt8](repeating: 0, count: width * height * 4)
        premultiplied.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.setBlendMode(.copy)
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }

        self.init(premultiplied: premultiplied, width: width, height: height, time: time)
    }

    // MARK: - Public
    // MARK: - Private
}
