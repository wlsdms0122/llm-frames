//
//  FrameMixerTests.swift
//  FramesQuartzTests
//
//  Created by JSilver on 11/29/26.
//

import Foundation
import Frames
@testable import FramesQuartz
import Testing

// A media source with a frame blend shows the mixed picture F = Fi + w (Fi+1 - Fi) of its two frames on premultiplied
// components and alpha, in the form its list's `compositing` names (FRAMES-31 The picture).
@Suite("FrameMixer Tests")
struct FrameMixerTests {
    // MARK: - Property
    // A two frame video of 2 by 2 pixels.
    private static let media = PinnedMedia(
        source: .file(PinnedFile(path: "/mixer/slow.mov", sha256: ""), frameTimes: [0, 1])
    )
    // Core Image rounds a result toward zero to a half float, which steps by 2^-11 from 0.5 to 1.
    private static let halfFloatRounding = 1.0 / 2048
    // The tolerance of a colour drawn under `linear` and taken back to the encoded form, as the blend mode tests give.
    private static let linearRounding = 0.002

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "two flat frames mix their code values under encoded and their light under linear by the weight of the second",
        arguments: [Compositing.encoded, .linear],
        [0.25, 0.5, 0.75]
    )
    func mixesFlatFrames(
        compositing: Compositing,
        weight: Double
    ) throws {
        // Given
        let first = Double(Float16(0.2))
        let second = Double(Float16(0.8))
        let sut = QuartzRenderer(decoder: ReadingDecoder(frameColors: [[first, first, first, 1], [second, second, second, 1]]))
        let list = try list(showing: mixed(weight: weight), compositing: compositing)

        // When
        let pixel = try sut.bitmap(of: list).pixel(x: 1, y: 1)

        // Then
        let expected: Double
        let tolerance: Double
        switch compositing {
        case .encoded:
            expected = first + weight * (second - first)
            tolerance = Self.halfFloatRounding

        case .linear:
            let light = TransferFunction.sRGB.decode(first)
            expected = TransferFunction.sRGB.encode(light + weight * (TransferFunction.sRGB.decode(second) - light))
            tolerance = Self.linearRounding
        }
        for channel in 0..<3 {
            #expect(abs(pixel[channel] - expected) <= tolerance, "\(compositing) at \(weight): \(pixel) is not \(expected)")
        }
        #expect(pixel[3] == 1)
    }

    @Test(
        "an opaque frame mixed with a transparent one at weight 0.5 is half covered, mixed premultiplied",
        arguments: [Compositing.encoded, .linear]
    )
    func mixesPremultiplied(compositing: Compositing) throws {
        // Given
        let grey = Double(Float16(0.8))
        let sut = QuartzRenderer(decoder: ReadingDecoder(frameColors: [[grey, grey, grey, 1], [0, 0, 0, 0]]))
        let list = try list(showing: mixed(weight: 0.5), compositing: compositing)

        // When
        let pixel = try sut.bitmap(of: list).pixel(x: 1, y: 1)

        // Then
        // Half the opaque grey's premultiplied components and alpha: its colour unchanged at alpha 0.5. A mix of the
        // unpremultiplied colours would give 0.2 premultiplied, and the second frame over the first at opacity 0.5
        // would give the grey opaque.
        let tolerance = compositing == .encoded ? Self.halfFloatRounding : Self.linearRounding
        for channel in 0..<3 {
            #expect(abs(pixel[channel] - grey / 2) <= tolerance, "\(compositing): \(pixel)")
        }
        #expect(abs(pixel[3] - 0.5) <= Self.halfFloatRounding, "\(compositing): \(pixel)")
    }

    @Test("two equal frames mixed under encoded give the frame alone bit for bit", arguments: [0.25, 0.5, 0.75])
    func keepsEqualFrames(weight: Double) throws {
        // Given
        let color = [0.3, 0.45, 0.6, 0.75].map { Double(Float16($0)) }
        let sut = QuartzRenderer(decoder: ReadingDecoder(frameColors: [color, color]))
        let alone = MediaFrame(media: Self.media, index: 0, play: .file)

        // When
        let mixed = try sut.bitmap(of: list(showing: mixed(weight: weight), compositing: .encoded))
        let frame = try sut.bitmap(of: list(showing: .frame(alone), compositing: .encoded))

        // Then
        #expect(mixed.pixels == frame.pixels)
        #expect(mixed.components(x: 0, y: 0) == color.map { Float16($0).bitPattern })
    }

    @Test("the metal renderer draws a mixed picture as quartz draws it", arguments: [Compositing.encoded, .linear])
    func drawsMixedPictureInMetal(compositing: Compositing) throws {
        // Given
        let colors = [[0.2, 0.4, 0.6, 1], [0.4, 0.2, 0, 0.5]]
        let list = try list(showing: mixed(weight: 0.25), compositing: compositing)
        let quartz = QuartzRenderer(decoder: ReadingDecoder(frameColors: colors))
        let sut = MetalRenderer(decoder: ReadingDecoder(frameColors: colors))

        // When
        let pixel = try sut.bitmap(of: list).pixel(x: 1, y: 1)

        // Then
        let expected = try quartz.bitmap(of: list).pixel(x: 1, y: 1)
        #expect(zip(pixel, expected).allSatisfy { abs($0 - $1) <= Self.halfFloatRounding }, "\(pixel) is not \(expected)")
    }

    // MARK: - Private
    // Frame 0 mixed with frame 1 at `weight`.
    private func mixed(weight: Double) throws -> SourcePicture {
        let blend = try #require(FrameBlend(weight: weight))

        return .mixed(try #require(MixedPicture(frame: MediaFrame(media: Self.media, index: 0, play: .file), blend: blend)))
    }

    // A transparent 2 by 2 list showing `source` over the whole of it.
    private func list(
        showing source: SourcePicture,
        compositing: Compositing
    ) -> DisplayList {
        let picture = PictureItem(
            source: .media(source),
            rectangle: nil,
            destination: Rectangle(x: 0, y: 0, width: 2, height: 2)
        )

        return DisplayList(
            size: Size(width: 2, height: 2),
            background: Color(written: "#00000000"),
            compositing: compositing,
            seed: 0,
            items: [DisplayItem(content: .picture(picture))]
        )
    }
}
