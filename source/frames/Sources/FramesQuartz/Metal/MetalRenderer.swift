//
//  MetalRenderer.swift
//  FramesQuartz
//
//  Created by JSilver on 11/25/26.
//

import CoreImage
import Foundation
import Frames
import IOSurface

// The `metal` renderer: composites display lists on the GPU with Core Image on the working values of FRAMES-26, each
// list in the form its `compositing` names (`LayerCompositor`), a path, glyphs, a page and the coverage of a mask
// drawn by the Core Graphics drawing of `quartz`. It accepts the lists `quartz` accepts, by the same check. A frame is
// a surface of the list's size, rendered once and finished before it is handed over.
package final class MetalRenderer: Renderer, Sendable {
    // MARK: - Property
    private let pictures: MediaPictureCache
    private let tables = LookUpTableCache()
    private let fonts = FontLibrary()
    private let surfaces = SurfacePool<Void>()
    private let drawn = DrawnLayerCache()

    // MARK: - Initializer
    // `budget` is the run's, which counts the media pictures of pixels the renderer keeps.
    package init(
        decoder: any MediaDecoder,
        budget: MemoryBudget = MemoryBudget(limit: .unlimited)
    ) {
        self.pictures = MediaPictureCache(decoder: decoder, budget: budget)
    }

    // MARK: - Lifecycle
    // The pictures of pixels the list reads raise the budget's `pictures` floor.
    package func check(_ list: DisplayList) throws {
        try DisplayListChecker(tables: tables).check(list)
        try pictures.reserve(for: list)
    }

    package func pictureBytes(of list: DisplayList) throws -> Int {
        try pictures.bytes(of: list)
    }

    // The list's media pictures are read before it is drawn, and once the frame is drawn, the media pictures it did not
    // use are let go of.
    package func frame(
        of list: DisplayList,
        upcoming: [DisplayList]
    ) throws -> Pixels {
        defer {
            pictures.frameDrawn()
            drawn.frameDrawn()
        }

        return try autoreleasepool {
            try pictures.read(list, before: upcoming)
            let raster = Raster(holding: list.size)
            guard let (surface, _, picture) = surfaces.surface(width: raster.width, height: raster.height) else {
                throw QuartzError.unmadeBitmap(width: raster.width, height: raster.height)
            }

            let drawer = FrameDrawer(pictures: pictures, tables: tables, fonts: fonts)
            let compositor = LayerCompositor(drawer: drawer, pictures: pictures, drawn: drawn)
            try render(try compositor.image(of: list), in: raster.bounds, of: list, to: surface)
            withExtendedLifetime(compositor) { }

            return .surface(picture)
        }
    }

    // MARK: - Public
    // MARK: - Private
    // Renders `bounds` of the image, the list composited, into the surface as encoded working values, unclamped and
    // undithered, and waits until the surface is written.
    private func render(
        _ image: CIImage,
        in bounds: CGRect,
        of list: DisplayList,
        to surface: IOSurfaceRef
    ) throws {
        let destination = CIRenderDestination(ioSurface: surface)
        destination.colorSpace = WorkingSpace.encoded
        destination.alphaMode = .premultiplied
        destination.isClamped = false
        destination.isDithered = false
        let task = try WorkingSpace.context(of: list.compositing, holdingSamples: list.holdsSamples)
            .startTask(toRender: image, from: bounds, to: destination, at: .zero)
        _ = try task.waitUntilCompleted()
    }
}
