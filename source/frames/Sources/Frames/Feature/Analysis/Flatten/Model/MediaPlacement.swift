//
//  MediaPlacement.swift
//  Frames
//
//  Created by JSilver on 11/17/26.
//

// Where a picture of media is drawn: the picture its source shows, and the map from output pixels into the pixels of
// its frame back through every transform, corner pin and nested list that holds it and the source rect it shows. The
// map is nil where the picture shows the whole frame, whose size in pixels evaluation does not know, or covers
// nothing.
struct MediaPlacement: Equatable, Sendable {
    // MARK: - Property
    let picture: SourcePicture
    let transform: Homography?

    // MARK: - Initializer
    init(
        picture: SourcePicture,
        transform: Homography?
    ) {
        self.picture = picture
        self.transform = transform
    }

    // MARK: - Public
    // MARK: - Private
}
