//
//  SquarePixelGrid.swift
//  FramesAVFoundation
//
//  Created by JSilver on 11/28/26.
//

import CoreImage
import CoreMedia
import Foundation

// The grid of square pixels a video's stored picture is shown on before its turn (FRAMES-1 Units): `aperture`, the
// clean aperture in stored pixels with a top left origin, carried onto `size` whole pixels, the aperture scaled by the
// pixel aspect ratio and rounded. A stored picture is taken onto the grid by the resampling every renderer resamples a
// picture by (FRAMES-21 Rules): each grid pixel is the mean of the aperture, each stored pixel a square of its value
// and its edge pixels extended outward, over a box centred on the image of the grid pixel's centre, as wide along each
// axis as the grid pixel's image and at least one stored pixel. The grid covers the aperture exactly, so every grid
// pixel is covered whole.
struct SquarePixelGrid: Sendable {
    // MARK: - Property
    // Renders a picture's samples as they are, with no colour matched, in single precision.
    private static let context = CIContext(options: [
        .workingColorSpace: NSNull(),
        .outputColorSpace: NSNull(),
        .workingFormat: CIFormat.RGBAf,
        .cacheIntermediates: false
    ])

    let storedSize: CGSize
    let aperture: CGRect
    let size: CGSize

    // The map from stored pixels to the grid's, both with a top left origin.
    var transform: CGAffineTransform {
        CGAffineTransform(translationX: -aperture.minX, y: -aperture.minY).concatenating(
            CGAffineTransform(scaleX: size.width / aperture.width, y: size.height / aperture.height)
        )
    }

    // Whether the grid is the stored pixels themselves.
    var isStored: Bool {
        aperture == CGRect(origin: .zero, size: storedSize) && size == storedSize
    }

    // MARK: - Initializer
    // The grid of a video track's format: its encoded dimensions, its clean aperture and its pixel aspect ratio, each
    // the whole stored picture or square pixels where the format writes none.
    init(format: CMVideoFormatDescription) {
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        let presentation = CMVideoFormatDescriptionGetPresentationDimensions(
            format,
            usePixelAspectRatio: true,
            useCleanAperture: true
        )
        self.init(
            storedSize: CGSize(width: Int(dimensions.width), height: Int(dimensions.height)),
            aperture: CMVideoFormatDescriptionGetCleanAperture(format, originIsAtTopLeft: true),
            size: CGSize(width: max(1, presentation.width.rounded()), height: max(1, presentation.height.rounded()))
        )
    }

    init(
        storedSize: CGSize,
        aperture: CGRect,
        size: CGSize
    ) {
        self.storedSize = storedSize
        self.aperture = aperture
        self.size = size
    }

    // MARK: - Public
    // `image`, a stored picture of `storedSize` with its extent at the origin, taken onto the grid: an image of `size`
    // at the origin, tagged with `image`'s colour space. Its samples are taken as they are, with no colour matched.
    func squared(_ image: CIImage) -> CIImage {
        if isStored { return image }

        let width = Int(storedSize.width)
        let height = Int(storedSize.height)
        var samples = [Float](repeating: 0, count: width * height * 4)
        samples.withUnsafeMutableBytes { buffer in
            Self.context.render(
                image,
                toBitmap: buffer.baseAddress!,
                rowBytes: width * 4 * MemoryLayout<Float>.size,
                bounds: CGRect(x: 0, y: 0, width: width, height: height),
                format: .RGBAf,
                colorSpace: nil
            )
        }
        let squared = resampled(samples)

        return CIImage(
            bitmapData: squared.withUnsafeBytes { Data($0) },
            bytesPerRow: Int(size.width) * 4 * MemoryLayout<Float>.size,
            size: size,
            format: .RGBAf,
            colorSpace: image.colorSpace
        )
    }

    // `samples`, RGBA of `storedSize`, rows top first, taken onto the grid: RGBA of `size`, rows top first. The
    // resampling is separable, since the grid's map scales each axis alone, so the rows are resampled across and then
    // the columns down.
    func resampled(_ samples: [Float]) -> [Float] {
        let width = Int(storedSize.width)
        let height = Int(storedSize.height)
        let gridWidth = Int(size.width)
        let gridHeight = Int(size.height)
        let across = Self.weights(count: gridWidth, from: aperture.minX, to: aperture.maxX, stored: width)
        let down = Self.weights(count: gridHeight, from: aperture.minY, to: aperture.maxY, stored: height)

        var rows = [Float](repeating: 0, count: gridWidth * height * 4)
        samples.withUnsafeBufferPointer { input in
            rows.withUnsafeMutableBufferPointer { output in
                nonisolated(unsafe) let input = input
                nonisolated(unsafe) let output = output
                DispatchQueue.concurrentPerform(iterations: height) { y in
                    for x in 0..<gridWidth {
                        Self.accumulate(across[x], from: input, into: output, at: (y * gridWidth + x) * 4) { source in
                            (y * width + source) * 4
                        }
                    }
                }
            }
        }

        var grid = [Float](repeating: 0, count: gridWidth * gridHeight * 4)
        rows.withUnsafeBufferPointer { input in
            grid.withUnsafeMutableBufferPointer { output in
                nonisolated(unsafe) let input = input
                nonisolated(unsafe) let output = output
                DispatchQueue.concurrentPerform(iterations: gridHeight) { y in
                    for x in 0..<gridWidth {
                        Self.accumulate(down[y], from: input, into: output, at: (y * gridWidth + x) * 4) { source in
                            (source * gridWidth + x) * 4
                        }
                    }
                }
            }
        }

        return grid
    }

    // MARK: - Private
    // The stored pixels each of `count` grid pixels along an axis is the mean of, with their weights, which sum to 1:
    // the box centred on the image of the grid pixel's centre in [`start`, `end`], the aperture along the axis, at
    // least one stored pixel wide, the part of it past either end of the aperture weighing on the pixel at that end.
    private static func weights(
        count: Int,
        from start: Double,
        to end: Double,
        stored: Int
    ) -> [[(index: Int, weight: Float)]] {
        let step = (end - start) / Double(count)
        let width = max(1, step)
        let first = min(max(Int(start.rounded(.down)), 0), stored - 1)
        let last = min(max(Int(end.rounded(.up)) - 1, 0), stored - 1)

        return (0..<count).map { index in
            let centre = start + (Double(index) + 0.5) * step
            let low = centre - width / 2
            let high = centre + width / 2
            var weights: [Int: Double] = [:]
            if low < start {
                weights[first, default: 0] += min(start, high) - low
            }
            if high > end {
                weights[last, default: 0] += high - max(end, low)
            }
            let inside = (max(low, start), min(high, end))
            if inside.0 < inside.1 {
                for pixel in Int(inside.0.rounded(.down))..<Int(inside.1.rounded(.up)) {
                    let overlap = min(inside.1, Double(pixel + 1)) - max(inside.0, Double(pixel))
                    guard overlap > 0 else { continue }

                    weights[min(max(pixel, first), last), default: 0] += overlap
                }
            }

            return weights.sorted { $0.key < $1.key }.map { (index: $0.key, weight: Float($0.value / width)) }
        }
    }

    // Writes the weighted sum of the RGBA pixels `weights` name in `input`, each found at the offset `offset` gives,
    // into `output` at `start`.
    private static func accumulate(
        _ weights: [(index: Int, weight: Float)],
        from input: UnsafeBufferPointer<Float>,
        into output: UnsafeMutableBufferPointer<Float>,
        at start: Int,
        offset: (Int) -> Int
    ) {
        var sum: (Float, Float, Float, Float) = (0, 0, 0, 0)
        for (index, weight) in weights {
            let pixel = offset(index)
            sum.0 += input[pixel] * weight
            sum.1 += input[pixel + 1] * weight
            sum.2 += input[pixel + 2] * weight
            sum.3 += input[pixel + 3] * weight
        }
        output[start] = sum.0
        output[start + 1] = sum.1
        output[start + 2] = sum.2
        output[start + 3] = sum.3
    }
}
