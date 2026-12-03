//
//  DrawnLayerCache.swift
//  FramesQuartz
//
//  Created by JSilver on 11/30/26.
//

import CoreGraphics
import CoreImage
import Frames
import os

// What `LayerCompositor` has Core Graphics draw, kept from the frame that drew it to the next: the layer of an item
// that reads nothing below it, the coverage of an item's masks and track matte, and the inside of a picture's outline
// with rounded corners and its border. An item that stays the same from one frame to the next, on the same raster, is
// drawn once for as long as it does, and the sample lists of one frame share what they draw alike. Each is kept for
// the very values it was drawn from, so what is kept is the picture drawing it again would give. Once a frame is
// drawn, `frameDrawn()` lets go of everything it did not use.
final class DrawnLayerCache: Sendable {
    // An item's layer: the item and the raster and form it is drawn on. The seed of the list it was written in is no
    // part of it, since a path and glyphs draw the same under every seed, and a list an item's track matte shows
    // carries its own.
    struct LayerKey: Equatable {
        let item: DisplayItem
        let raster: Raster
        let compositing: Compositing
    }

    // An item's coverage: its masks and track matte, the raster they are drawn on and the whole pixels of it, rows
    // from the top, the coverage is drawn over.
    struct CoverageKey: Equatable {
        let mask: [ItemMask]
        let trackMatte: ItemTrackMatte?
        let region: CGRect
        let raster: Raster
    }

    // A picture's outline: what of it is drawn, its rectangle and corner radii, the transform that carries them, and
    // the raster, the whole pixels of it, rows from the top, and the form it is drawn on. The picture's source is no
    // part of it, so a video that stays where it is has its outline drawn once.
    struct OutlineKey: Equatable {
        enum Part: Equatable {
            // The coverage of what lies inside the outline.
            case inside
            // The border along the outline.
            case border(MediaBorder)
        }

        let part: Part
        let destination: Rectangle
        let radius: CornerRadii
        let transform: Frames.AffineTransform
        let area: CGRect
        let raster: Raster
        let compositing: Compositing
    }

    private struct Kept<Key, Value> {
        let key: Key
        let image: Value
        // Whether the frame being drawn has used it.
        var isUsed: Bool
    }

    // MARK: - Property
    private let layers = OSAllocatedUnfairLock<[Kept<LayerKey, CIImage?>]>(uncheckedState: [])
    private let coverages = OSAllocatedUnfairLock<[Kept<CoverageKey, CIImage?>]>(uncheckedState: [])
    private let outlines = OSAllocatedUnfairLock<[Kept<OutlineKey, CIImage>]>(uncheckedState: [])

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // The layer kept for `key`, or the one `draw` gives, kept. A layer is nil where the item covers none of the raster.
    func layer(
        for key: LayerKey,
        drawing draw: () throws -> CIImage?
    ) rethrows -> CIImage? {
        try Self.image(for: key, in: layers, drawing: draw)
    }

    // The coverage kept for `key`, or the one `draw` gives, kept. A coverage is nil where the item has neither masks
    // nor a track matte.
    func coverage(
        for key: CoverageKey,
        drawing draw: () throws -> CIImage?
    ) rethrows -> CIImage? {
        try Self.image(for: key, in: coverages, drawing: draw)
    }

    // The part of a picture's outline kept for `key`, or the one `draw` gives, kept.
    func outline(
        for key: OutlineKey,
        drawing draw: () throws -> CIImage
    ) rethrows -> CIImage {
        try Self.image(for: key, in: outlines, drawing: draw)
    }

    // Lets go of what the frame just drawn did not use.
    func frameDrawn() {
        Self.drop(in: layers)
        Self.drop(in: coverages)
        Self.drop(in: outlines)
    }

    // MARK: - Private
    private static func image<Key: Equatable, Value>(
        for key: Key,
        in kept: OSAllocatedUnfairLock<[Kept<Key, Value>]>,
        drawing draw: () throws -> Value
    ) rethrows -> Value {
        let found = kept.withLockUnchecked { kept -> Value? in
            guard let index = kept.firstIndex(where: { $0.key == key }) else { return nil }

            kept[index].isUsed = true

            return kept[index].image
        }
        if let found { return found }

        let image = try draw()
        kept.withLockUnchecked { $0.append(Kept(key: key, image: image, isUsed: true)) }

        return image
    }

    private static func drop<Key, Value>(in kept: OSAllocatedUnfairLock<[Kept<Key, Value>]>) {
        kept.withLockUnchecked { kept in
            kept.removeAll { !$0.isUsed }
            for index in kept.indices {
                kept[index].isUsed = false
            }
        }
    }
}
