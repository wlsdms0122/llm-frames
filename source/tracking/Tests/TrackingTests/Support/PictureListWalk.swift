//
//  PictureListWalk.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

@testable import Tracking

// A walk over pictures held in memory.
final class PictureListWalk: PictureWalk {
    // MARK: - Property
    private let indices: [Int]
    private let picture: (Int) -> GreyImage
    private var position = 0

    // MARK: - Initializer
    init(
        indices: [Int],
        picture: @escaping (Int) -> GreyImage
    ) {
        self.indices = indices
        self.picture = picture
    }

    // MARK: - Public
    func next() throws -> GreyImage {
        defer { position += 1 }

        return picture(indices[position])
    }

    // MARK: - Private
}
