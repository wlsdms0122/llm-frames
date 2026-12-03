//
//  TemplateAlignerTests.swift
//  TrackingTests
//
//  Created by JSilver on 12/2/26.
//

import Foundation
import CoreGraphics
import ImageIO
import simd
import Testing
import UniformTypeIdentifiers
@testable import Tracking

@Suite("TemplateAligner Tests")
struct TemplateAlignerTests {
    // MARK: - Property
    private let size = Size(width: 640, height: 360)
    private let focal = 600.0
    private let frameCount = 40
    private let posterSize = Size(width: 400, height: 280)
    private let target = Quad(Rectangle(x: 60, y: 50, width: 280, height: 180))
    // Where the resources' pictures lie in the frames they are cut from.
    private let origin = Point(x: 181, y: 78)

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a target under a bar over 28 % of it, in H.264 video, aligned from a third of a pixel off, is found where it lies",
        arguments: [(0.3, 0.0), (-0.3, 0), (0, 0.3), (0, -0.3), (0.25, 0.25)]
    )
    func alignsCoveredTarget(offset: (x: Double, y: Double)) throws {
        // Given
        let first = try corners(at: 0)
        let truth = try corners(at: 18)
        let sut = try #require(TemplateAligner(target: first, on: try picture("nod-left-0")))
        let homography = try #require(Homography(from: first, to: truth))
        let guess = simd_double3x3(rows: [
            simd_double3(1, 0, offset.x),
            simd_double3(0, 1, offset.y),
            simd_double3(0, 0, 1)
        ]) * simd_double3x3(rows: [
            simd_double3(homography.a, homography.c, homography.tx),
            simd_double3(homography.b, homography.d, homography.ty),
            simd_double3(homography.g, homography.h, homography.i)
        ])

        // When
        let alignment = try #require(sut.align(on: sut.pyramid(of: try picture("nod-left-18")), from: guess))

        // Then
        let error = zip(first.corners, truth.corners).map { from, to in
            let carried = alignment.homography * simd_double3(from.x, from.y, 1)
            return hypot(carried.x / carried.z - to.x, carried.y / carried.z - to.y)
        }.max() ?? 0
        #expect(error <= 0.3, "corner \(error) px")
    }

    @Test("a line of text whose edges a lossy compression has moved keeps its detail as inliers where it lies")
    func keepsCompressedEdges() throws {
        // Given
        let size = Size(width: 640, height: 160)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let canvas = Canvas(context: context, size: size)
        canvas.fill(red: 255, green: 255, blue: 255)
        let line = canvas.draw("Order 3 shipped to Seoul", font: "Helvetica-Bold", size: 40, x: 60, y: 50)
        let drawn = try #require(context.makeImage())
        let target = Quad(Rectangle(x: line.x - 4, y: line.y - 4, width: line.width + 8, height: line.height + 8))
        let picture = try #require(GreyImage(picture: drawn))
        let sut = try #require(TemplateAligner(target: target, on: picture))
        let decoded = try compressed(drawn, quality: 0.05)
        let frame = try #require(GreyImage(picture: decoded))

        // When
        let alignment = try #require(sut.align(on: sut.pyramid(of: frame), from: matrix_identity_double3x3))

        // Then
        #expect(alignment.inlierVarianceShare >= 0.98, "share \(alignment.inlierVarianceShare)")
    }

    // MARK: - Private
    // `picture` encoded as JPEG at `quality`, from 0 to 1, and decoded.
    private func compressed(
        _ picture: CGImage,
        quality: Double
    ) throws -> CGImage {
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(
            destination,
            picture,
            [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        #expect(CGImageDestinationFinalize(destination))
        let source = try #require(CGImageSourceCreateWithData(data, nil))

        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    // The target's corners on frame `index` of the resources' video, a poster nodding with a bar growing over the
    // target from its left, in the resources' pictures.
    private func corners(at index: Int) throws -> Quad {
        let placement = PlaneMotion.nod.pose(at: index, of: frameCount).corners(of: posterSize, focal: focal, on: size)
        let posterRectangle = Quad(Rectangle(x: 0, y: 0, width: posterSize.width, height: posterSize.height))
        let homography = try #require(Homography(from: posterRectangle, to: placement))
        let corners = try #require(homography.apply(to: target))

        return Quad(
            topLeft: Point(x: corners.topLeft.x - origin.x, y: corners.topLeft.y - origin.y),
            topRight: Point(x: corners.topRight.x - origin.x, y: corners.topRight.y - origin.y),
            bottomRight: Point(x: corners.bottomRight.x - origin.x, y: corners.bottomRight.y - origin.y),
            bottomLeft: Point(x: corners.bottomLeft.x - origin.x, y: corners.bottomLeft.y - origin.y)
        )
    }

    // The resource `name`, a binary PGM of 8-bit grey: a frame of 640 by 360 H.264 video at 1.5 Mbit/s as decoded,
    // cut about the target.
    private func picture(_ name: String) throws -> GreyImage {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "pgm", subdirectory: "Resources"))
        let data = try Data(contentsOf: url)
        let fields = data.split(separator: UInt8(ascii: "\n"), maxSplits: 3, omittingEmptySubsequences: false)
        let lines = fields.prefix(3).map { String(decoding: $0, as: UTF8.self) }
        let dimensions = lines[1].split(separator: " ").compactMap { Int($0) }
        #expect(lines[0] == "P5" && lines[2] == "255" && dimensions.count == 2)
        let values = fields[3].map { Float($0) / 255 }

        return GreyImage(width: dimensions[0], height: dimensions[1], values: values)
    }
}
