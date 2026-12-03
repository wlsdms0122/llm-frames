//
//  PAMImage.swift
//  FramesTestMedia
//
//  Created by JSilver on 11/28/26.
//

import Foundation

// One image of a PAM stream as a reader that follows the netpbm PAM specification takes it: the values of its header
// lines by keyword, its comment lines without their `#` and the space after it, in order, and its raster.
package struct PAMImage: Equatable, Sendable {
    // MARK: - Property
    package let width: Int
    package let height: Int
    package let depth: Int
    package let maxValue: Int
    package let tupleType: String
    package let comments: [String]
    package let pixels: Data

    // MARK: - Initializer
    package init(
        width: Int,
        height: Int,
        depth: Int,
        maxValue: Int,
        tupleType: String,
        comments: [String],
        pixels: Data
    ) {
        self.width = width
        self.height = height
        self.depth = depth
        self.maxValue = maxValue
        self.tupleType = tupleType
        self.comments = comments
        self.pixels = pixels
    }

    // MARK: - Public
    // The value of the first comment `# <key> <value>`, nil where the header has none.
    package func comment(_ key: String) -> String? {
        comments.first { $0.hasPrefix(key + " ") }.map { String($0.dropFirst(key.count + 1)) }
    }

    // MARK: - Private
}
