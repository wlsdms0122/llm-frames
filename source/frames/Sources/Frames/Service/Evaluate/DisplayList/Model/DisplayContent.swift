//
//  DisplayContent.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

package enum DisplayContent: Equatable, Sendable {
    case picture(PictureItem)
    case path(PathItem)
    case glyphs(GlyphsItem)
    case adjust(AdjustItem)

    // MARK: - Property
    var hasGrain: Bool {
        switch self {
        case let .picture(picture):
            picture.hasGrain

        case let .adjust(adjust):
            adjust.hasGrain

        case .path, .glyphs:
            false
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
