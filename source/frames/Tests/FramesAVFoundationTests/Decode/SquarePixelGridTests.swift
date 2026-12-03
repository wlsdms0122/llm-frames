//
//  SquarePixelGridTests.swift
//  FramesAVFoundationTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
@testable import FramesAVFoundation
import Testing

// The grid of square pixels a video's stored picture is taken onto, by the resampling of FRAMES-21 Rules.
@Suite("SquarePixelGrid Tests")
struct SquarePixelGridTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a grid twice as wide as its aperture gives each stored pixel at its own centre and the line between them")
    func enlargesBilinearly() {
        // Given
        let sut = SquarePixelGrid(
            storedSize: CGSize(width: 2, height: 1),
            aperture: CGRect(x: 0, y: 0, width: 2, height: 1),
            size: CGSize(width: 4, height: 1)
        )

        // When
        let grid = sut.resampled(Self.samples([0, 1]))

        // Then
        #expect(Self.reds(of: grid) == [0, 0.25, 0.75, 1])
    }

    @Test("a grid narrower than its aperture gives the mean of the stored pixels each grid pixel covers")
    func shrinksByArea() {
        // Given
        let sut = SquarePixelGrid(
            storedSize: CGSize(width: 3, height: 1),
            aperture: CGRect(x: 0, y: 0, width: 3, height: 1),
            size: CGSize(width: 2, height: 1)
        )

        // When
        let grid = sut.resampled(Self.samples([0, 3, 6]))

        // Then
        #expect(zip(Self.reds(of: grid), [1, 5]).allSatisfy { abs($0 - $1) < 1e-5 })
    }

    @Test("a grid of a clean aperture of whole pixels at its own size gives the aperture's own pixels")
    func cropsToAperture() {
        // Given
        let sut = SquarePixelGrid(
            storedSize: CGSize(width: 4, height: 2),
            aperture: CGRect(x: 1, y: 1, width: 2, height: 1),
            size: CGSize(width: 2, height: 1)
        )

        // When
        let grid = sut.resampled(Self.samples([0, 1, 2, 3, 4, 5, 6, 7]))

        // Then
        #expect(Self.reds(of: grid) == [5, 6])
        #expect(!sut.isStored)
        #expect(sut.transform == CGAffineTransform(translationX: -1, y: -1))
    }

    @Test("a grid of the whole stored picture at its own size is the stored pixels")
    func isStoredWhenSquare() {
        // Given
        let sut = SquarePixelGrid(
            storedSize: CGSize(width: 4, height: 2),
            aperture: CGRect(x: 0, y: 0, width: 4, height: 2),
            size: CGSize(width: 4, height: 2)
        )

        // When
        let grid = sut.resampled(Self.samples([0, 1, 2, 3, 4, 5, 6, 7]))

        // Then
        #expect(sut.isStored)
        #expect(Self.reds(of: grid) == [0, 1, 2, 3, 4, 5, 6, 7])
    }

    // MARK: - Private
    // RGBA samples whose every component is the value given for its pixel.
    private static func samples(_ values: [Float]) -> [Float] {
        values.flatMap { [$0, $0, $0, $0] }
    }

    private static func reds(of samples: [Float]) -> [Float] {
        stride(from: 0, to: samples.count, by: 4).map { samples[$0] }
    }
}
