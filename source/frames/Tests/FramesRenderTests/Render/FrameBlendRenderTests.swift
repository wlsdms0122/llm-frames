//
//  FrameBlendRenderTests.swift
//  FramesRenderTests
//
//  Created by JSilver on 11/29/26.
//

import CoreGraphics
import Foundation
import FramesAVFoundation
import FramesQuartz
import FramesTestMedia
import Testing

@testable import Frames

// The mixed picture of two frames of an image sequence (FRAMES-31 The picture) drawn by `metal` against `quartz` on the
// same display lists and decoder (FRAMES-24 Tolerances), placed, filtered and under motion blur (FRAMES-29).
@Suite("Frame Blend Render Tests", .serialized, .ownThread)
struct FrameBlendRenderTests {
    // MARK: - Property
    private static let sourceSize = Size(width: 64, height: 48)
    private static let outputSize = Size(width: 160, height: 120)
    private static let weight = 0.3

    private let directory: TemporaryDirectory

    // MARK: - Initializer
    init() throws {
        directory = try TemporaryDirectory()
    }

    // MARK: - Test
    @Test(
        "metal draws a mixed picture placed, turned, rounded and filtered within the tolerances of quartz in both forms",
        arguments: [false, true],
        [Compositing.encoded, .linear]
    )
    func agreesWithQuartz(
        isNextTransparent: Bool,
        compositing: Compositing
    ) throws {
        // Given
        let media = try sequence(isNextTransparent: isNextTransparent)
        let frame = MediaFrame(media: media, index: 0, play: .file)
        let blend = try #require(FrameBlend(weight: Self.weight))
        let mixed = try #require(MixedPicture(frame: frame, blend: blend))
        let decoder = AVFoundationDecoder()
        let reference = QuartzRenderer(decoder: decoder)
        let sut = MetalRenderer(decoder: decoder)

        for (name, placed) in placements() {
            let list = list(of: placed(.mixed(mixed)), compositing: compositing)

            // When
            let bitmap = try sut.bitmap(of: list)

            // Then
            let agreement = RendererAgreement(of: bitmap, against: try reference.bitmap(of: list))
            let summary = "\(name), \(compositing), next transparent \(isNextTransparent): \(agreement.summary)"
            print("frame blend \(summary)")
            #expect(agreement.flatLargest <= 0x1p-9, "\(summary)")
            #expect(agreement.flatMean <= 0x1p-12, "\(summary)")
            #expect(agreement.otherLargest <= 0x1p-9, "\(summary)")
            #expect(agreement.otherMean <= 0x1p-12, "\(summary)")
        }
    }

    @Test(
        "metal's mixed picture is each frame drawn alone mixed by the weight, alpha in both forms and colour under encoded",
        arguments: [false, true],
        [Compositing.encoded, .linear]
    )
    func mixesFramesDrawnAlone(
        isNextTransparent: Bool,
        compositing: Compositing
    ) throws {
        // Given
        let media = try sequence(isNextTransparent: isNextTransparent)
        let frame = MediaFrame(media: media, index: 0, play: .file)
        let blend = try #require(FrameBlend(weight: Self.weight))
        let mixed = try #require(MixedPicture(frame: frame, blend: blend))
        let sut = MetalRenderer(decoder: AVFoundationDecoder())

        // The placements with no filter, which reads the colours it is given in no affine way.
        for (name, placed) in placements().prefix(3) {
            // When
            let bitmap = try sut.bitmap(of: list(of: placed(.mixed(mixed)), compositing: compositing))
            let first = try sut.bitmap(of: list(of: placed(.frame(frame)), compositing: compositing))
            let second = try sut.bitmap(of: list(of: placed(.frame(mixed.next)), compositing: compositing))

            // Then
            // Resampling and covering are linear in the premultiplied values they are given, so they keep the mix of
            // alpha in both forms and of the encoded colours under `encoded`.
            let components = compositing == .encoded ? 0..<4 : 3..<4
            var largest = 0.0
            var apart = 0.0
            for y in 0..<Int(Self.outputSize.height) {
                for x in 0..<Int(Self.outputSize.width) {
                    let pixel = bitmap.pixel(x: x, y: y)
                    let firstPixel = first.pixel(x: x, y: y)
                    let secondPixel = second.pixel(x: x, y: y)
                    for component in components {
                        let expected = firstPixel[component] + Self.weight * (secondPixel[component] - firstPixel[component])
                        largest = max(largest, abs(pixel[component] - expected) / max(1, abs(expected)))
                        apart = max(apart, abs(secondPixel[component] - firstPixel[component]))
                    }
                }
            }
            let summary = "\(name), \(compositing), next transparent \(isNextTransparent): largest \(largest), apart \(apart)"
            print("frame blend mix \(summary)")
            #expect(apart >= 0.5, "\(summary)")
            #expect(largest <= 0x1p-9, "\(summary)")
        }
    }

    @Test("a sliding slowed clip with frameBlending and motionBlur shows its mixed picture in every sample on both renderers")
    func mixesUnderMotionBlur() throws {
        // Given
        let folder = try sequenceFolder()
        let document = { (frameBlending: Bool) in
            try DocumentResolver().resolve(#"""
                { "kind": "sequence", "format": { "size": [160, 120], "fps": 25 },
                  "storyline": [ { "kind": "media", "media": { "kind": "imageSequence", "directory": "\#(folder)", "fps": 25 },
                                   "speed": 0.25, "frameBlending": \#(frameBlending), "motionBlur": true,
                                   "keyframes": [ { "at": 0, "position": [40, 60], "ease": "linear" }, { "at": 0.32, "position": [120, 60] } ] } ] }
                """#)
        }
        // At 0.04 the media time is 0.01, a quarter of the way from frame 0 to frame 1.
        let list = Evaluator().displayList(of: try document(true), at: 0.04)
        let unblended = Evaluator().displayList(of: try document(false), at: 0.04)
        let decoder = AVFoundationDecoder()
        let reference = QuartzRenderer(decoder: decoder)
        let sut = MetalRenderer(decoder: decoder)

        // When
        let bitmap = try sut.bitmap(of: list)

        // Then
        guard case let .samples(samples) = list.content else {
            Issue.record("the frame has no sample lists")
            return
        }
        let weights = samples.map(weights(in:))
        #expect(samples.count > 1)
        #expect(weights.allSatisfy { $0 == [0.25] }, "\(weights)")
        let quartz = try reference.bitmap(of: list)
        let agreement = RendererAgreement(of: bitmap, against: quartz)
        print("frame blend motion blur: \(agreement.summary)")
        #expect(agreement.flatLargest <= 0x1p-9, "\(agreement.summary)")
        #expect(agreement.flatMean <= 0x1p-12, "\(agreement.summary)")
        #expect(agreement.otherLargest <= 0x1p-9, "\(agreement.summary)")
        #expect(agreement.otherMean <= 0x1p-12, "\(agreement.summary)")
        for (name, frame) in [("metal", bitmap), ("quartz", quartz)] {
            let mix = RendererAgreement(of: frame, against: try reference.bitmap(of: unblended)).mean
            print("frame blend motion blur \(name) from frame 0 alone: \(mix)")
            #expect(mix >= 0x1p-8, "\(name): \(mix)")
        }
    }

    // MARK: - Private
    // Each placement of the set as a picture item of a source: at its own size on whole pixels, scaled down and turned,
    // scaled up by part of a pixel with its corners rounded, and scaled with a filter that reads its neighbours.
    private func placements() -> [(String, (SourcePicture) -> DisplayItem)] {
        let width = Self.sourceSize.width
        let height = Self.sourceSize.height
        let turn = CGAffineTransform(translationX: -60, y: -50)
            .concatenating(CGAffineTransform(rotationAngle: 17 * Double.pi / 180))
            .concatenating(CGAffineTransform(translationX: 60, y: 50))

        return [
            ("own size", { source in
                Self.item(source, destination: Rectangle(x: 12, y: 10, width: width, height: height))
            }),
            ("scaled down and turned", { source in
                Self.item(
                    source,
                    destination: Rectangle(x: 40.375, y: 35.625, width: width * 0.625, height: height * 0.625),
                    transform: Frames.AffineTransform(a: turn.a, b: turn.b, c: turn.c, d: turn.d, tx: turn.tx, ty: turn.ty)
                )
            }),
            ("scaled up and rounded", { source in
                Self.item(
                    source,
                    destination: Rectangle(x: 5.25, y: 4.75, width: width * 2.25, height: height * 2.25),
                    radius: CornerRadii(topLeft: 12, topRight: 0, bottomRight: 20.5, bottomLeft: 6)
                )
            }),
            ("scaled and filtered", { source in
                Self.item(
                    source,
                    destination: Rectangle(x: 20.5, y: 15.5, width: width * 1.375, height: height * 1.375),
                    filter: [FilterEntry(operations: [.contrast(amount: 1.25), .blur(radius: 1.5)])]
                )
            })
        ]
    }

    // The weights of the mixed pictures the items show, through the nested lists they show, in order.
    private func weights(in items: [DisplayItem]) -> [Double] {
        items.flatMap { item -> [Double] in
            guard case let .picture(picture) = item.content else { return [] }

            switch picture.source {
            case let .media(.mixed(mixed)):
                return [mixed.blend.weight]

            case .media(.frame):
                return []

            case let .displayList(nested):
                guard case let .items(nestedItems) = nested.content else { return [] }

                return weights(in: nestedItems)
            }
        }
    }

    // A transparent list of the output's size of the one item, in the form `compositing` names.
    private func list(
        of item: DisplayItem,
        compositing: Compositing
    ) -> DisplayList {
        DisplayList(
            size: Self.outputSize,
            background: Color(written: "#00000000"),
            compositing: compositing,
            seed: 0,
            items: [item]
        )
    }

    // The two frame image sequence at 25 fps of the folder `sequenceFolder` writes.
    private func sequence(isNextTransparent: Bool) throws -> PinnedMedia {
        let folder = try sequenceFolder(isNextTransparent: isNextTransparent)
        let files = ["0000.png", "0001.png"].map { name in
            PinnedFile(path: (folder as NSString).appendingPathComponent(name), sha256: "")
        }

        return PinnedMedia(source: .imageSequence(files, frameTimes: [0, 0.04]))
    }

    // A folder of two detailed 16-bit frames: pixel (i, j) of frame 0 holds (((3i + 5j) mod 17) / 16,
    // ((7i + 2j) mod 13) / 12, (i + j) mod 2) at alpha 1, and frame 1 holds (((5i + 3j) mod 11) / 10, (i mod 4) / 3,
    // 1 - (i + j) mod 2) at alpha ((i + 2j) mod 5) / 4, or is transparent where `isNextTransparent`.
    private func sequenceFolder(isNextTransparent: Bool = false) throws -> String {
        let folder = directory.file(isNextTransparent ? "transparent" : "detailed")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let colors: [(Int, Int) -> [CGFloat]?] = [
            { column, row in
                [
                    CGFloat((3 * column + 5 * row) % 17) / 16,
                    CGFloat((7 * column + 2 * row) % 13) / 12,
                    CGFloat((column + row) % 2),
                    1
                ]
            },
            { column, row in
                guard !isNextTransparent else { return nil }

                return [
                    CGFloat((5 * column + 3 * row) % 11) / 10,
                    CGFloat(column % 4) / 3,
                    CGFloat(1 - (column + row) % 2),
                    CGFloat((column + 2 * row) % 5) / 4
                ]
            }
        ]
        for (index, color) in colors.enumerated() {
            let path = (folder as NSString).appendingPathComponent(String(format: "%04d.png", index))
            try ImageWriter(size: Self.sourceSize, bitsPerComponent: 16).write(to: path) { canvas in
                for row in 0..<Int(Self.sourceSize.height) {
                    for column in 0..<Int(Self.sourceSize.width) {
                        guard let components = color(column, row) else { continue }

                        canvas.context.setFillColor(CGColor(colorSpace: colorSpace, components: components)!)
                        canvas.context.fill(CGRect(x: column, y: row, width: 1, height: 1))
                    }
                }
            }
        }

        return folder
    }

    // A picture item of the whole of `source` in `destination`.
    private static func item(
        _ source: SourcePicture,
        destination: Rectangle,
        transform: Frames.AffineTransform = .identity,
        radius: CornerRadii = .zero,
        filter: [FilterEntry] = []
    ) -> DisplayItem {
        let picture = PictureItem(
            source: .media(source),
            rectangle: nil,
            destination: destination,
            filter: filter,
            radius: radius
        )

        return DisplayItem(transform: transform, content: .picture(picture))
    }
}
