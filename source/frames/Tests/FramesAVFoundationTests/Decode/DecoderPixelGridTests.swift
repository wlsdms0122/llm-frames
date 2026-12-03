//
//  DecoderPixelGridTests.swift
//  FramesAVFoundationTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import Frames
import FramesAVFoundation
import FramesTestMedia
import Metal
import Testing

// Every picture of a video is on the media pixel grid (FRAMES-1 Units): the stored picture's clean aperture, its pixels
// made square by the pixel aspect ratio, at the size `probe` reports. Each video is 128 by 64 stored pixels, white,
// with a black block over stored columns 48 to 80 and rows 16 to 48, and black columns outside a centred aperture 96
// pixels wide where it writes one. Serialized, so that the tests running at once read far fewer files with AVFoundation
// than the 64 at once at which its reads stop finishing (FRAMES-21 Notes).
@Suite("Decoder Pixel Grid Tests", .serialized, .ownThread)
struct DecoderPixelGridTests {
    // MARK: - Property
    private static let frameTimes = (0..<3).map { Double($0) / 30 }

    private let storedSize = Size(width: 128, height: 64)
    private let aperture = Size(width: 96, height: 64)

    // MARK: - Initializer
    // MARK: - Test
    @Test("a video of pixel aspect 2:1 is read at twice its stored width, its block where square pixels put it")
    func readsPixelAspect() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("aspect.mov")
        try await write(to: file, pixelAspectRatio: (2, 1), cleanAperture: nil)
        let sut = AVFoundationDecoder()

        // When
        let probed = try #require(try sut.probedMedia(of: file)?.video)
        let picture = try sut.picture(
            of: .video(file, frameTimes: probed.frames),
            atFrame: 1,
            play: .file,
            reading: .analysis(colorSpace: nil)
        )

        // Then
        #expect(probed.size == Size(width: 256, height: 64))
        #expect(picture.width == 256 && picture.height == 64)
        #expect(luma(in: picture.bitmap, x: 128, y: 32) < 40)
        #expect(luma(in: picture.bitmap, x: 80, y: 32) > 215)
        #expect(luma(in: picture.bitmap, x: 176, y: 32) > 215)
    }

    @Test("a video with a clean aperture is probed and read at the aperture's size, its block moved by the aperture")
    func readsCleanAperture() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("aperture.mov")
        try await write(to: file, pixelAspectRatio: (1, 1), cleanAperture: aperture)
        let sut = AVFoundationDecoder()

        // When
        let probed = try #require(try sut.probedMedia(of: file)?.video)
        let picture = try sut.picture(
            of: .video(file, frameTimes: probed.frames),
            atFrame: 1,
            play: .file,
            reading: .analysis(colorSpace: nil)
        )

        // Then
        #expect(probed.size == aperture)
        #expect(picture.width == 96 && picture.height == 64)
        expectApertureBlock(in: picture.bitmap, scale: 1)
    }

    @Test(
        "a video with a clean aperture of whole pixels converted on the GPU gives the picture the CPU gives",
        .enabled(if: MTLCreateSystemDefaultDevice() != nil, "the GPU conversion needs a Metal device")
    )
    func convertsCleanApertureOnGPU() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("aperture.mov")
        try await write(to: file, pixelAspectRatio: (1, 1), cleanAperture: aperture)
        let media = MediaFile.video(file, frameTimes: Self.frameTimes)
        let sut = AVFoundationDecoder(conversion: .gpu)
        let reference = AVFoundationDecoder(conversion: .cpu)

        // When
        let converted = try sut.picture(of: media, atFrame: 1, play: .file, reading: .tagged)
        let expected = try reference.picture(of: media, atFrame: 1, play: .file, reading: .tagged)

        // Then
        guard case .surface = converted else {
            Issue.record("the frame was not converted on the GPU")
            return
        }
        #expect(converted.width == 96 && converted.height == 64)
        #expect(expected.width == 96 && expected.height == 64)
        expectApertureBlock(in: converted.bitmap, scale: 1)
        expectApertureBlock(in: expected.bitmap, scale: 1)
    }

    @Test("a video of pixel aspect 2:1 with a clean aperture is read at the aperture made square")
    func readsPixelAspectWithCleanAperture() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let file = directory.file("both.mov")
        try await write(to: file, pixelAspectRatio: (2, 1), cleanAperture: aperture)
        let sut = AVFoundationDecoder()

        // When
        let probed = try #require(try sut.probedMedia(of: file)?.video)
        let pictureSize = try sut.pictureSize(of: .video(file, frameTimes: probed.frames))
        let picture = try sut.picture(
            of: .video(file, frameTimes: probed.frames),
            atFrame: 1,
            play: .file,
            reading: .tagged
        )

        // Then
        #expect(probed.size == Size(width: 192, height: 64))
        #expect(pictureSize == probed.size)
        #expect(picture.width == 192 && picture.height == 64)
        expectApertureBlock(in: picture.bitmap, scale: 2)
    }

    // MARK: - Private
    private func write(
        to file: String,
        pixelAspectRatio: (horizontal: Int, vertical: Int),
        cleanAperture: Size?
    ) async throws {
        let writer = MovieWriter(
            size: storedSize,
            frameTimes: Self.frameTimes,
            end: 0.1,
            pixelAspectRatio: pixelAspectRatio,
            cleanAperture: cleanAperture
        )
        try await writer.write(to: file) { canvas, _ in
            canvas.fill(red: 255, green: 255, blue: 255)
            canvas.fill(Rectangle(x: 0, y: 0, width: 16, height: 64), red: 0, green: 0, blue: 0)
            canvas.fill(Rectangle(x: 112, y: 0, width: 16, height: 64), red: 0, green: 0, blue: 0)
            canvas.fill(Rectangle(x: 48, y: 16, width: 32, height: 32), red: 0, green: 0, blue: 0)
        }
    }

    // The block over stored columns 48 to 80 lies over aperture columns 32 to 64, each `scale` grid pixels wide, and
    // the aperture's edges are white: the black columns outside it are not in the picture.
    private func expectApertureBlock(
        in picture: Bitmap,
        scale: Int
    ) {
        #expect(luma(in: picture, x: 48 * scale, y: 32) < 40)
        #expect(luma(in: picture, x: 4 * scale, y: 32) > 215)
        #expect(luma(in: picture, x: 16 * scale, y: 32) > 215)
        #expect(luma(in: picture, x: 80 * scale, y: 32) > 215)
        #expect(luma(in: picture, x: 92 * scale, y: 32) > 215)
        #expect(luma(in: picture, x: 48 * scale, y: 4) > 215)
    }

    // The mean of a pixel's red, green and blue, each as its nearest 8 bit code value.
    private func luma(
        in picture: Bitmap,
        x: Int,
        y: Int
    ) -> Int {
        let components: [Int]
        if picture.depth == .halfFloat {
            let start = y * picture.bytesPerRow + x * 8
            components = picture.pixels[start..<start + 8].withUnsafeBytes { bytes in
                bytes.bindMemory(to: Float16.self).map { Int((Double($0) * 255).rounded()) }
            }
        } else {
            let start = y * picture.bytesPerRow + x * 4
            components = picture.pixels[start..<start + 4].map(Int.init)
        }

        return (components[0] + components[1] + components[2]) / 3
    }
}
