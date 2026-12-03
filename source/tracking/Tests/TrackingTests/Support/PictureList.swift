//
//  PictureList.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
@testable import Tracking

// The pictures of a test's frames, held in memory, so a tracker reads them as drawn with no coding between. It counts
// the pictures read, which a test of where a walk stops reads.
final class PictureList: PictureSource {
    // MARK: - Property
    let frameTimes: [Double]
    private(set) var reads: [Int] = []

    private let pictures: [GreyImage]

    // MARK: - Initializer
    init(
        frameTimes: [Double],
        pictures: [GreyImage]
    ) {
        self.frameTimes = frameTimes
        self.pictures = pictures
    }

    // Each of `values` holds `width` times `height` grey values row by row from the top left, read as 8-bit sRGB
    // components, as the pictures frames writes hold them.
    convenience init(
        frameTimes: [Double],
        values: [[Float]],
        width: Int,
        height: Int
    ) {
        let pictures = values.map { values in
            GreyImage(width: width, height: height, values: values.map { ($0 * 255).rounded() / 255 })
        }
        self.init(frameTimes: frameTimes, pictures: pictures)
    }

    // Pictures of `size` that `draw` draws on a canvas for each of `frameTimes` in turn, read as 8-bit sRGB
    // components.
    convenience init(
        size: Size,
        frameTimes: [Double],
        draw: (Canvas, Int) -> Void
    ) {
        let pictures = frameTimes.indices.map { index in
            let context = CGContext(
                data: nil,
                width: Int(size.width),
                height: Int(size.height),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            draw(Canvas(context: context, size: size), index)

            return GreyImage(picture: context.makeImage()!)!
        }
        self.init(frameTimes: frameTimes, pictures: pictures)
    }

    // MARK: - Public
    func pictures(atFrames indices: [Int]) throws -> any PictureWalk {
        PictureListWalk(indices: indices) { [self] index in
            reads.append(index)

            return pictures[index]
        }
    }

    // MARK: - Private
}
