//
//  PlaneTemplateTests.swift
//  TrackingTests
//
//  Created by JSilver on 12/1/26.
//

import Foundation
import Testing
@testable import Tracking

@Suite("PlaneTemplate Tests")
struct PlaneTemplateTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("the pixels of a quarter of a template, of one value on the other value, hold three quarters of its variance")
    func sharesVarianceByDistanceFromMean() {
        // Given
        let sut = template(of: (0..<16 * 16).map { $0 % 16 >= 10 ? 1 : 0 })
        let light = sut.values.indices.filter { sut.values[$0] == 1 }
        let dark = sut.values.indices.filter { sut.values[$0] == 0 }

        // When
        let lightShare = sut.varianceShare(of: light)
        let darkShare = sut.varianceShare(of: dark)

        // Then
        #expect(light.count * 3 == dark.count)
        #expect(abs(lightShare - 0.75) < 1e-9)
        #expect(abs(darkShare - 0.25) < 1e-9)
        #expect(sut.varianceShare(of: []) == 0)
    }

    @Test("no pixels of a template of one value hold a share of its variance")
    func sharesNoVarianceOfFlatTemplate() {
        // Given
        let sut = template(of: [Float](repeating: 0.5, count: 16 * 16))

        // When
        let share = sut.varianceShare(of: Array(sut.values.indices))

        // Then
        #expect(share == 0)
    }

    // MARK: - Private
    // The template of the 8 by 8 pixels from (4, 4) of a 16 by 16 image of `values`.
    private func template(of values: [Float]) -> PlaneTemplate {
        PlaneTemplate(
            image: GreyImage(width: 16, height: 16, values: values),
            quad: [CGPoint(x: 4, y: 4), CGPoint(x: 12, y: 4), CGPoint(x: 12, y: 12), CGPoint(x: 4, y: 12)],
            centroid: CGPoint(x: 8, y: 8),
            scale: 4,
            maximumCount: 1000
        )
    }
}
