//
//  TranslationSearchTests.swift
//  TrackingTests
//
//  Created by JSilver on 12/3/26.
//

import Foundation
import Testing
import simd
@testable import Tracking

@Suite("TranslationSearch Tests")
struct TranslationSearchTests {
    // MARK: - Property
    private let size = Size(width: 640, height: 360)

    // MARK: - Initializer
    // MARK: - Test
    @Test("the first place found for a target moved by a translation within reach is where it moved, to the pixel")
    func findsMovedTarget() throws {
        // Given
        let poster = GreyTexture.poster(width: 400, height: 280, seed: 7)
        let background = GreyTexture.poster(width: 640, height: 360, seed: 31)
        let movie = PlaneMovie(size: size, poster: poster, background: background) { index in
            Quad(Rectangle(x: index == 0 ? 120 : 220, y: index == 0 ? 40 : 70, width: 400, height: 280))
        }
        let first = GreyImage(width: 640, height: 360, values: movie.picture(at: 0))
        let second = GreyImage(width: 640, height: 360, values: movie.picture(at: 1))
        let target = Quad(Rectangle(x: 180, y: 90, width: 280, height: 180))
        let sut = try #require(TranslationSearch(target: target, on: first))

        // When
        let starts = sut.starts(
            on: [second.smoothed()],
            around: [matrix_identity_double3x3],
            count: 3,
            minimumScore: 0.8
        )

        // Then
        let start = try #require(starts.first)
        #expect(start.columns.2 == simd_double3(100, 30, 1))
    }

    @Test("the places of a list's rows beside the target are kept as starts, the target's own first")
    func keepsRowsBesideTarget() throws {
        // Given
        let list = ScrolledList(spacing: 70, isRepeating: false)
        let offsets = [0.0, 50]
        let media = PictureList(size: size, frameTimes: [0, 1.0 / 30]) { canvas, index in
            list.draw(on: canvas, scrolledBy: offsets[index])
        }
        let pictures = try media.pictures(atFrames: [0, 1])
        let first = try pictures.next()
        let second = try pictures.next()
        let sut = try #require(TranslationSearch(target: Quad(list.row(2, scrolledBy: 0)), on: first))

        // When
        let starts = sut.starts(
            on: [second.smoothed()],
            around: [matrix_identity_double3x3],
            count: 3,
            minimumScore: 0.8
        )

        // Then
        #expect(starts.first?.columns.2 == simd_double3(0, -50, 1))
        #expect(starts.contains { $0.columns.2 == simd_double3(0, 20, 1) })
    }

    @Test("no place is given on a frame where none correlates with the template at the minimum score")
    func givesNoPlaceBelowMinimumScore() throws {
        // Given
        let first = GreyTexture.poster(width: 640, height: 360, seed: 7)
        let other = GreyTexture.poster(width: 640, height: 360, seed: 99)
        let target = Quad(Rectangle(x: 180, y: 90, width: 280, height: 180))
        let sut = try #require(
            TranslationSearch(target: target, on: GreyImage(width: 640, height: 360, values: first.values))
        )

        // When
        let starts = sut.starts(
            on: [GreyImage(width: 640, height: 360, values: other.values).smoothed()],
            around: [matrix_identity_double3x3],
            count: 3,
            minimumScore: 0.8
        )

        // Then
        #expect(starts.isEmpty)
    }

    // MARK: - Private
}
