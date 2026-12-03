//
//  ProbedImage.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// The probed facts of an image file: the size of its picture as it is displayed, whether it carries alpha, and its
// colour facts, nil where the decoder reads none.
package struct ProbedImage: Equatable, Sendable {
    // MARK: - Property
    package let size: Size
    package let hasAlpha: Bool
    package let colorSpace: ProbedColorSpace?

    // MARK: - Initializer
    package init(
        size: Size,
        hasAlpha: Bool = false,
        colorSpace: ProbedColorSpace? = nil
    ) {
        self.size = size
        self.hasAlpha = hasAlpha
        self.colorSpace = colorSpace
    }

    // MARK: - Public
    // MARK: - Private
}
