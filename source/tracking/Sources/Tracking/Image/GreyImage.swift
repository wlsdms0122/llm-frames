//
//  GreyImage.swift
//  Tracking
//
//  Created by JSilver on 11/16/26.
//

import Accelerate
import CoreGraphics

// Grey values from 0 to 1, row by row from the top left. A pixel outside the picture it was read from is NaN and
// takes no part in a comparison.
struct GreyImage: Sendable {
    // MARK: - Property
    let width: Int
    let height: Int
    let values: [Float]

    // MARK: - Initializer
    init(
        width: Int,
        height: Int,
        values: [Float]
    ) {
        self.width = width
        self.height = height
        self.values = values
    }

    // The luma of `picture`, its sRGB encoded components weighted as Rec. 709 weights them. Its colour is taken
    // premultiplied, as over black. It is drawn into 8 bits a component in its own colour space, so its values are
    // not converted, and nil where it is not RGB or cannot be drawn.
    init?(picture: CGImage) {
        guard
            let colorSpace = picture.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
            colorSpace.model == .rgb
        else {
            return nil
        }

        let width = picture.width
        let height = picture.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { pixels in
            guard
                let context = CGContext(
                    data: pixels.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else {
                return false
            }
            context.interpolationQuality = .none
            context.setBlendMode(.copy)
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))

            return true
        }
        guard isDrawn else { return nil }

        var values = [Float](repeating: 0, count: width * height)
        for index in 0..<(width * height) {
            let red = Float(pixels[index * 4])
            let green = Float(pixels[index * 4 + 1])
            let blue = Float(pixels[index * 4 + 2])
            values[index] = (0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255
        }

        self.init(width: width, height: height, values: values)
    }

    // MARK: - Public
    func value(
        x: Int,
        y: Int
    ) -> Float {
        values[y * width + x]
    }

    // The `width` by `height` pixels from `column` and `row`, which lie in the image.
    func cropped(
        column: Int,
        row: Int,
        width: Int,
        height: Int
    ) -> GreyImage {
        var cropped: [Float] = []
        cropped.reserveCapacity(width * height)
        for y in row..<(row + height) {
            let start = y * self.width + column
            cropped.append(contentsOf: values[start..<(start + width)])
        }

        return GreyImage(width: width, height: height, values: cropped)
    }

    // Half the size, each pixel the mean of the two by two it covers that lie inside the picture.
    func halved() -> GreyImage {
        let halfWidth = max(1, width / 2)
        let halfHeight = max(1, height / 2)
        var halved = [Float](repeating: .nan, count: halfWidth * halfHeight)
        values.withUnsafeBufferPointer { values in
            for y in 0..<halfHeight {
                for x in 0..<halfWidth {
                    var sum: Float = 0
                    var count: Float = 0
                    for row in (2 * y)..<min(2 * y + 2, height) {
                        for column in (2 * x)..<min(2 * x + 2, width) {
                            let value = values[row * width + column]
                            guard !value.isNaN else { continue }
                            sum += value
                            count += 1
                        }
                    }
                    if count > 0 { halved[y * halfWidth + x] = sum / count }
                }
            }
        }

        return GreyImage(width: halfWidth, height: halfHeight, values: halved)
    }

    // The image under the binomial filter (1 4 6 4 1) / 16 along each axis, a Gaussian of standard deviation 1. A
    // pixel outside the picture stays outside, and one inside is the weighted mean of those under the filter that
    // lie inside: the filtered values over the filtered share of each pixel that lies inside.
    func smoothed() -> GreyImage {
        let sums = filtered(values.map { $0.isNaN ? 0 : $0 })
        let shares = filtered(values.map { $0.isNaN ? 0 : 1 })
        var smoothed = vDSP.divide(sums, shares)
        for index in values.indices where values[index].isNaN {
            smoothed[index] = .nan
        }

        return GreyImage(width: width, height: height, values: smoothed)
    }

    // The image and `levels` more, each the one before halved.
    func pyramid(levels: Int) -> [GreyImage] {
        var pyramid = [self]
        for _ in 0..<levels {
            pyramid.append(pyramid[pyramid.count - 1].halved())
        }

        return pyramid
    }

    // MARK: - Private
    // `values` under the binomial filter along each axis, with 0 past the picture's sides.
    private func filtered(_ values: [Float]) -> [Float] {
        let taps: [Float] = [1.0 / 16, 4.0 / 16, 6.0 / 16, 4.0 / 16, 1.0 / 16]
        var rows = [Float](repeating: 0, count: values.count)
        var padded = [Float](repeating: 0, count: width + 4)
        for row in 0..<height {
            padded.replaceSubrange(2..<(width + 2), with: values[(row * width)..<((row + 1) * width)])
            rows.withUnsafeMutableBufferPointer { rows in
                vDSP_conv(padded, 1, taps, 1, rows.baseAddress! + row * width, 1, vDSP_Length(width), 5)
            }
        }

        var columns = [Float](repeating: 0, count: values.count)
        rows.withUnsafeBufferPointer { rows in
            columns.withUnsafeMutableBufferPointer { columns in
                for row in 0..<height {
                    let sum = columns.baseAddress! + row * width
                    for tap in 0..<5 where row + tap - 2 >= 0 && row + tap - 2 < height {
                        var weight = taps[tap]
                        vDSP_vsma(rows.baseAddress! + (row + tap - 2) * width, 1, &weight, sum, 1, sum, 1, vDSP_Length(width))
                    }
                }
            }
        }

        return columns
    }
}
