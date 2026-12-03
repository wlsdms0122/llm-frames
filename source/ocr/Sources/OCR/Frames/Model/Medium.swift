//
//  Medium.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

// The medium read: its picture's size in media pixels, a page's in points, and whether it is one picture or plays in
// media time.
struct Medium: Equatable, Sendable {
    // MARK: - Property
    let size: Size
    let kind: MediumKind

    // MARK: - Initializer
    init(
        size: Size,
        kind: MediumKind
    ) {
        self.size = size
        self.kind = kind
    }

    // MARK: - Public
    // MARK: - Private
}
