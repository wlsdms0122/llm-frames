//
//  FrameMixer.swift
//  FramesQuartz
//
//  Created by JSilver on 11/29/26.
//

import CoreImage
import Frames

// The mixed picture of frame i and frame i + 1 of one medium (FRAMES-31 The picture): F = Fi + w (Fi+1 - Fi) at each
// pixel of the frames' grid, on each premultiplied component and alpha, by the `filterMix` kernel in 32-bit float.
// `mixed` is the kernel's image left unrendered, which the context that renders it reads the frames into its working
// form for, so it mixes code values under `encoded` and light under `linear`: `metal` composites it as it is in the
// form of the list it renders. `mix` computes it in the context of the form `compositing` names and holds it in that
// form as half floats at the frames' size, each value Core Image rounds toward zero to a half float, a picture `quartz`
// then draws as it draws a frame.
struct FrameMixer {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // `frame` and `next` are the decoder's pictures of frame i and frame i + 1, of one size, their extents at (0, 0),
    // and `weight` is frame i + 1's. The result has their extent.
    func mixed(
        _ frame: CIImage,
        with next: CIImage,
        by weight: Double
    ) throws -> CIImage {
        let name = "filterMix"
        let kernel = try KernelLibrary.shared.colorKernel(named: name)
        guard let mixed = kernel.apply(extent: frame.extent, arguments: [frame, next, weight]) else {
            throw QuartzError.kernelFailed(name: name)
        }

        return mixed
    }

    // `frame` and `next` are the decoder's pictures of frame i and frame i + 1, of one size, and `weight` is frame
    // i + 1's.
    func renderedMix(
        _ frame: SourceImage,
        with next: SourceImage,
        by weight: Double,
        compositing: Compositing
    ) throws -> SourceImage {
        let mixed = try mixed(frame.picture, with: next.picture, by: weight)
        let image = try FrameContext.cgImage(of: mixed, in: frame.picture.extent, compositing: compositing)

        return SourceImage(image, of: frame.size, transform: .identity)
    }

    // MARK: - Private
}
