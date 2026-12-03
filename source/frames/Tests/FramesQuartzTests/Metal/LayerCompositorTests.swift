//
//  LayerCompositorTests.swift
//  FramesQuartzTests
//
//  Created by JSilver on 11/29/26.
//

import Foundation
import Frames
@testable import FramesQuartz
import Testing

// `metal` makes every picture on the GPU, of a media frame, of the mixed picture of two frames (FRAMES-31 The picture)
// or of a nested list, and leaves the items that are no picture to the drawing of `quartz`.
@Suite("LayerCompositor Tests")
struct LayerCompositorTests {
    // MARK: - Property
    // A two frame video of 2 by 2 pixels.
    private static let media = PinnedMedia(
        source: .file(PinnedFile(path: "/compositor/slow.mov", sha256: ""), frameTimes: [0, 1])
    )
    private static let whole = Rectangle(x: 0, y: 0, width: 2, height: 2)

    // MARK: - Initializer
    // MARK: - Test
    @Test("a picture of a frame and a picture of a mixed picture are made on the GPU", arguments: [false, true])
    func makesPictureOnGPU(isMixed: Bool) throws {
        // Given
        let frame = MediaFrame(media: Self.media, index: 0, play: .file)
        let blend = try #require(FrameBlend(weight: 0.25))
        let mixed = try #require(MixedPicture(frame: frame, blend: blend))
        let source: SourcePicture = isMixed ? .mixed(mixed) : .frame(frame)
        let item = DisplayItem(content: .picture(PictureItem(source: .media(source), rectangle: nil, destination: Self.whole)))
        let list = list(of: item)
        let sut = compositor()

        // When
        let picture = try sut.picture(of: item, in: list, seed: 0, on: Raster(holding: list.size))

        // Then
        #expect(picture != nil)
    }

    @Test("a picture of a nested list, one with a corner pin among them, is made on the GPU", arguments: [false, true])
    func makesNestedPictureOnGPU(hasCornerPin: Bool) throws {
        // Given
        let frame = MediaFrame(media: Self.media, index: 0, play: .file)
        let inner = list(of: DisplayItem(content: .picture(PictureItem(source: .media(.frame(frame)), rectangle: nil, destination: Self.whole))))
        let picture = PictureItem(
            source: .displayList(inner),
            rectangle: nil,
            destination: Self.whole,
            cornerPin: hasCornerPin ? Quad(Self.whole) : nil
        )
        let item = DisplayItem(opacity: 0.5, content: .picture(picture))
        let list = list(of: item)
        let sut = compositor()

        // When
        let made = try sut.picture(of: item, in: list, seed: 0, on: Raster(holding: list.size))

        // Then
        #expect(made?.extent == CGRect(x: 0, y: 0, width: 2, height: 2))
    }

    @Test("a path is left to the drawing of quartz")
    func leavesPath() throws {
        // Given
        let item = DisplayItem(content: .path(PathItem(filling: Self.whole, color: Color(written: "#FFFFFF"))))
        let list = list(of: item)
        let sut = compositor()

        // When
        let made = try sut.picture(of: item, in: list, seed: 0, on: Raster(holding: list.size))

        // Then
        #expect(made == nil)
    }

    // MARK: - Private
    // A compositor of the frame of two flat frames.
    private func compositor() -> LayerCompositor {
        let decoder = ReadingDecoder(frameColors: [[0.2, 0.4, 0.6, 1], [0.4, 0.2, 0, 0.5]])
        let pictures = MediaPictureCache(decoder: decoder, budget: MemoryBudget(limit: .unlimited))
        let drawer = FrameDrawer(pictures: pictures, tables: LookUpTableCache(), fonts: FontLibrary())

        return LayerCompositor(drawer: drawer, pictures: pictures, drawn: DrawnLayerCache())
    }

    // A transparent 2 by 2 list of the one item.
    private func list(of item: DisplayItem) -> DisplayList {
        DisplayList(size: Size(width: 2, height: 2), background: Color(written: "#00000000"), seed: 0, items: [item])
    }
}
