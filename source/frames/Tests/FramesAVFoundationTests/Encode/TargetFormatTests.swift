//
//  TargetFormatTests.swift
//  FramesAVFoundationTests
//
//  Created by JSilver on 12/2/26.
//

import AVFoundation
import Foundation
import Frames
import Testing
@testable import FramesAVFoundation

@Suite("TargetFormat Tests")
struct TargetFormatTests {
    // MARK: - Property
    private let size = Size(width: 64, height: 48)

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a delivery's video is at the quality a compressed video of the high level is, in SDR and HDR alike",
        arguments: [ColorSpace.srgb, .rec2100PQ]
    )
    func deliversAtHighLevel(space: ColorSpace) throws {
        // Given
        let output = ColorConversion(space: space)
        let codec: VideoCodec = space.isHighDynamicRange ? .hevc : .h264
        let sut = TargetFormat(target: .delivery(path: "a.mp4", output: output))
        let high = TargetFormat(target: .compressed(path: "b.mp4", codec: codec, quality: .high, size: size, output: output))

        // When
        let quality = try videoQuality(of: sut)

        // Then
        #expect(quality == (try videoQuality(of: high)))
    }

    // MARK: - Private
    private func videoQuality(of format: TargetFormat) throws -> Double {
        let settings = format.videoSettings(width: Int(size.width), height: Int(size.height))
        let compression = try #require(settings[AVVideoCompressionPropertiesKey] as? [String: Any])

        return try #require(compression[AVVideoQualityKey] as? Double)
    }
}
