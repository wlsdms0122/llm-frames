//
//  Compositing+KernelArgument.swift
//  FramesQuartz
//
//  Created by JSilver on 11/30/26.
//

import Frames

extension Compositing {
    // MARK: - Property
    // The argument a kernel takes for the form its samples are in: 1 for the linear form and 0 for the encoded one.
    var kernelArgument: Double {
        self == .linear ? 1 : 0
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
