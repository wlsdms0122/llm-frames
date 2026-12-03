//
//  ResamplingSource.swift
//  FramesQuartz
//
//  Created by JSilver on 11/29/26.
//

import CoreGraphics
import CoreImage

// A picture's source as `PictureResampler` reads it: `picture` is a Core Image image, its extent at (0, 0), which may
// be left unrendered until the image drawn from it is rendered, `size` is the source's own size, which a picture's
// region is measured in, and `transform` carries those coordinates into the picture's pixels, y pointing down.
struct ResamplingSource {
    // MARK: - Property
    let picture: CIImage
    let size: CGSize
    let transform: CGAffineTransform

    // MARK: - Initializer
    init(
        _ picture: CIImage,
        of size: CGSize,
        transform: CGAffineTransform
    ) {
        self.picture = picture
        self.size = size
        self.transform = transform
    }

    // MARK: - Public
    // MARK: - Private
}
