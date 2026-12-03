//
//  SampleAverager.swift
//  FramesQuartz
//
//  Created by JSilver on 11/30/26.
//

import CoreGraphics
import CoreImage

// The mean of the pictures of a frame's sample lists on the GPU (`SampleKernelSource`): each premultiplied component
// summed in the order the pictures are given and divided once by their number, left unrendered. A context that works
// in 32-bit floats (`WorkingSpace.context(of:holdingSamples:)`) holds a sum Core Image keeps as an intermediate image
// without rounding it.
struct SampleAverager {
    // MARK: - Property
    private static let sumName = "sampleSum"
    private static let meanName = "sampleMean"

    // MARK: - Initializer
    // MARK: - Public
    // `pictures` are in one form and cover `extent`, which the mean covers.
    func mean(
        of pictures: [CIImage],
        over extent: CGRect
    ) throws -> CIImage {
        guard let first = pictures.first else { return .empty() }

        let add = try KernelLibrary.shared.colorKernel(named: Self.sumName)
        let divide = try KernelLibrary.shared.colorKernel(named: Self.meanName)
        let sum = try pictures.dropFirst().reduce(first) { sum, picture in
            guard let added = add.apply(extent: extent, arguments: [sum, picture]) else {
                throw QuartzError.kernelFailed(name: Self.sumName)
            }

            return added
        }
        guard let mean = divide.apply(extent: extent, arguments: [sum, Double(pictures.count)]) else {
            throw QuartzError.kernelFailed(name: Self.meanName)
        }

        return mean
    }

    // MARK: - Private
}
