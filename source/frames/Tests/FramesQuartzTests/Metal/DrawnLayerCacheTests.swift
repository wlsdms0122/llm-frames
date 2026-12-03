//
//  DrawnLayerCacheTests.swift
//  FramesQuartzTests
//
//  Created by JSilver on 11/30/26.
//

import CoreImage
import Foundation
import Frames
@testable import FramesQuartz
import Testing

// What `metal` has Core Graphics draw is kept from the frame that drew it to the next, and no longer.
@Suite("DrawnLayerCache Tests")
struct DrawnLayerCacheTests {
    // MARK: - Property
    private static let whole = Rectangle(x: 0, y: 0, width: 2, height: 2)

    // MARK: - Initializer
    // MARK: - Test
    @Test("a layer is drawn once for the frame that draws it and the frame after")
    func keepsLayerForNextFrame() {
        // Given
        let sut = DrawnLayerCache()
        var draws = 0
        let draw = { () -> CIImage? in
            draws += 1
            return CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        // When
        let first = sut.layer(for: key(), drawing: draw)
        let sharedInFrame = sut.layer(for: key(), drawing: draw)
        sut.frameDrawn()
        let next = sut.layer(for: key(), drawing: draw)

        // Then
        #expect(draws == 1)
        #expect(first === sharedInFrame)
        #expect(first === next)
    }

    @Test("a layer a frame did not use is drawn again")
    func dropsUnusedLayer() {
        // Given
        let sut = DrawnLayerCache()
        var draws = 0
        let draw = { () -> CIImage? in
            draws += 1
            return nil
        }
        _ = sut.layer(for: key(), drawing: draw)
        sut.frameDrawn()

        // When
        sut.frameDrawn()
        _ = sut.layer(for: key(), drawing: draw)

        // Then
        #expect(draws == 2)
    }

    @Test("a layer is kept for its item, raster and form alone")
    func keepsLayerPerKey() {
        // Given
        let sut = DrawnLayerCache()
        var draws = 0
        let draw = { () -> CIImage? in
            draws += 1
            return nil
        }
        let keys = [
            key(),
            key(color: "#FF0000"),
            key(raster: Raster(holding: Size(width: 4, height: 4))),
            key(compositing: .linear)
        ]

        // When
        for key in keys {
            _ = sut.layer(for: key, drawing: draw)
        }

        // Then
        #expect(draws == keys.count)
    }

    @Test("a coverage is drawn once for its masks, region and raster, and a nil one is kept as nil")
    func keepsCoverage() {
        // Given
        let sut = DrawnLayerCache()
        var draws = 0
        let draw = { () -> CIImage? in
            draws += 1
            return nil
        }
        let raster = Raster(holding: Size(width: 2, height: 2))
        let key = DrawnLayerCache.CoverageKey(mask: [], trackMatte: nil, region: raster.bounds, raster: raster)
        let other = DrawnLayerCache.CoverageKey(
            mask: [],
            trackMatte: nil,
            region: CGRect(x: 0, y: 0, width: 1, height: 1),
            raster: raster
        )

        // When
        let first = sut.coverage(for: key, drawing: draw)
        sut.frameDrawn()
        let next = sut.coverage(for: key, drawing: draw)
        _ = sut.coverage(for: other, drawing: draw)

        // Then
        #expect(first == nil)
        #expect(next == nil)
        #expect(draws == 2)
    }

    @Test("a coverage is drawn once for a track matte whose list draws the same in the frame after")
    func keepsCoverageOfUnchangedTrackMatte() {
        // Given
        let sut = DrawnLayerCache()
        var draws = 0
        let draw = { () -> CIImage? in
            draws += 1
            return nil
        }
        let raster = Raster(holding: Size(width: 2, height: 2))
        let keys = [3, 4].map { frame in
            let source = DisplayList(
                size: Size(width: 2, height: 2),
                background: Color(written: "#00000000"),
                seed: frame,
                items: [DisplayItem(content: .path(PathItem(filling: Self.whole, color: Color(written: "#FFFFFF"))))]
            )

            return DrawnLayerCache.CoverageKey(
                mask: [],
                trackMatte: ItemTrackMatte(source: source, mode: .alpha, isInverted: false),
                region: raster.bounds,
                raster: raster
            )
        }

        // When
        _ = sut.coverage(for: keys[0], drawing: draw)
        sut.frameDrawn()
        _ = sut.coverage(for: keys[1], drawing: draw)

        // Then
        #expect(draws == 1)
    }

    @Test("an outline is drawn once for the part of it drawn, its geometry, transform, area, raster and form")
    func keepsOutlinePerKey() {
        // Given
        let sut = DrawnLayerCache()
        var draws = 0
        let draw = { () -> CIImage in
            draws += 1
            return CIImage.empty()
        }
        let border = MediaBorder(width: 2, color: Color(written: "#FFFFFF"))
        let keys = [
            outlineKey(),
            outlineKey(part: .border(border)),
            outlineKey(radius: 3),
            outlineKey(transform: Frames.AffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 1, ty: 0)),
            outlineKey(compositing: .linear)
        ]

        // When
        for key in keys {
            _ = sut.outline(for: key, drawing: draw)
        }
        sut.frameDrawn()
        for key in keys {
            _ = sut.outline(for: key, drawing: draw)
        }

        // Then
        #expect(draws == keys.count)
    }

    // MARK: - Private
    private func outlineKey(
        part: DrawnLayerCache.OutlineKey.Part = .inside,
        radius: CornerRadii = 4,
        transform: Frames.AffineTransform = .identity,
        compositing: Compositing = .encoded
    ) -> DrawnLayerCache.OutlineKey {
        let raster = Raster(holding: Size(width: 2, height: 2))

        return DrawnLayerCache.OutlineKey(
            part: part,
            destination: Self.whole,
            radius: radius,
            transform: transform,
            area: raster.bounds,
            raster: raster,
            compositing: compositing
        )
    }

    private func key(
        color: String = "#FFFFFF",
        raster: Raster = Raster(holding: Size(width: 2, height: 2)),
        compositing: Compositing = .encoded
    ) -> DrawnLayerCache.LayerKey {
        DrawnLayerCache.LayerKey(
            item: DisplayItem(content: .path(PathItem(filling: Self.whole, color: Color(written: color)))),
            raster: raster,
            compositing: compositing
        )
    }
}
