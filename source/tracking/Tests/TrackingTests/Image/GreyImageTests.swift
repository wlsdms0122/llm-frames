//
//  GreyImageTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/16/26.
//

import CoreGraphics
import Foundation
import Testing
@testable import Tracking

@Suite("GreyImage Tests")
struct GreyImageTests {
    // MARK: - Property
    // Red, white and half transparent white, not premultiplied, as a PNG and the picture stream hold them.
    private let colours: [[UInt8]] = [[255, 0, 0, 255], [255, 255, 255, 255], [255, 255, 255, 128]]

    // MARK: - Initializer
    // MARK: - Test
    @Test("a picture becomes its Rec. 709 luma, its colour taken over black, whether its alpha is premultiplied or not")
    func readsLuma() throws {
        // Given
        let straight = try picture(of: colours, alpha: .last)
        let premultiplied = try picture(
            of: colours.map { colour in colour.prefix(3).map { UInt8((Double($0) * Double(colour[3]) / 255).rounded()) } + [colour[3]] },
            alpha: .premultipliedLast
        )

        // When
        let sut = [straight, premultiplied].compactMap(GreyImage.init(picture:))

        // Then
        #expect(sut.count == 2)
        for image in sut {
            #expect(image.width == 3)
            #expect(image.height == 1)
            for (value, expected) in zip(image.values, [0.2126, 1, 128.0 / 255]) {
                #expect(abs(Double(value) - expected) < 0.003, "\(image.values)")
            }
        }
    }

    @Test("smoothing spreads a pixel by the binomial weights along each axis and leaves a flat picture as it is")
    func smoothsByBinomialWeights() {
        // Given
        var values = [Float](repeating: 0, count: 81)
        values[40] = 256
        let sut = GreyImage(width: 9, height: 9, values: values)
        let flat = GreyImage(width: 4, height: 3, values: [Float](repeating: 0.25, count: 12))

        // When
        let smoothed = sut.smoothed()

        // Then
        let weights: [Float] = [1, 4, 6, 4, 1]
        for row in 0..<5 {
            for column in 0..<5 {
                #expect(smoothed.value(x: column + 2, y: row + 2) == weights[row] * weights[column])
            }
        }
        #expect(smoothed.value(x: 1, y: 4) == 0)
        #expect(flat.smoothed().values == flat.values)
    }

    @Test("smoothing takes the pixels outside the picture out of each mean and leaves them outside")
    func smoothsAroundPixelsOutside() {
        // Given
        let sut = GreyImage(width: 4, height: 1, values: [.nan, 1, 0, 0])

        // When
        let smoothed = sut.smoothed()

        // Then
        #expect(smoothed.values[0].isNaN)
        #expect(smoothed.values[1] == 6.0 / 11)
        #expect(smoothed.values[2] == 4.0 / 14)
        #expect(smoothed.values[3] == 1.0 / 11)
    }

    @Test("a grey picture's 8-bit components are read as they are, with no conversion")
    func readsComponentsUnconverted() throws {
        // Given
        let greys: [UInt8] = [0, 1, 37, 128, 200, 254, 255]
        let picture = try picture(of: greys.map { [$0, $0, $0, 255] }, alpha: .last)

        // When
        let sut = try #require(GreyImage(picture: picture))

        // Then
        #expect(sut.values.map { Int(($0 * 255).rounded()) } == greys.map(Int.init))
    }

    // MARK: - Private
    // One row of RGBA pixels in sRGB at 8 bits a component.
    private func picture(
        of colours: [[UInt8]],
        alpha: CGImageAlphaInfo
    ) throws -> CGImage {
        let provider = try #require(CGDataProvider(data: Data(colours.flatMap { $0 }) as CFData))
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))

        return try #require(CGImage(
            width: colours.count,
            height: 1,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: colours.count * 4,
            space: space,
            bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
    }
}
