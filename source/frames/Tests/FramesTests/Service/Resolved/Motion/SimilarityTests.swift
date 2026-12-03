//
//  SimilarityTests.swift
//  FramesTests
//
//  Created by JSilver on 11/16/26.
//

import Foundation
import Testing

@testable import Frames

@Suite("Similarity Tests")
struct SimilarityTests {
    // MARK: - Property
    private let reference = ClipMotionSample(time: 1, position: Point(x: 50, y: 25), scale: 2, rotation: 10)

    // MARK: - Initializer
    // MARK: - Test
    @Test("the reference frame's own sample is the identity, exactly")
    func takesIdentity() {
        // Given
        let reference = ClipMotionSample(time: 1, position: Point(x: 13.7, y: 291.3), scale: 1.37, rotation: -41.3)

        // When
        let sut = Similarity(from: reference, to: reference)

        // Then
        #expect(sut.transform == .identity)
    }

    @Test("a sample moved, scaled and turned gives M(x) = (s / s₀) R(θ - θ₀) (x - p₀) + p, clockwise positive in y-down pixels")
    func takesSimilarity() {
        // Given
        let sample = ClipMotionSample(time: 2, position: Point(x: 250, y: -15), scale: 3, rotation: 40)

        // When
        let sut = Similarity(from: reference, to: sample)

        // Then
        #expect(abs(sut.scale - 1.5) < 1e-12)
        #expect(abs(sut.rotation - 30) < 1e-12)
        expectClose(sut.carry(Point(x: 50, y: 25)), Point(x: 250, y: -15))
        expectClose(sut.carry(Point(x: 100, y: 25)), Point(x: 250 + 75 * cos(Double.pi / 6), y: -15 + 75 * sin(Double.pi / 6)))
    }

    @Test("a quarter turn clockwise takes the direction right to down")
    func takesQuarterTurn() {
        // Given
        let reference = ClipMotionSample(time: 1, position: Point(x: 50, y: 25))
        let turned = ClipMotionSample(time: 2, position: Point(x: 50, y: 25), rotation: 90)

        // When
        let sut = Similarity(from: reference, to: turned)

        // Then
        #expect(abs(sut.rotation - 90) < 1e-12)
        #expect(abs(sut.scale - 1) < 1e-12)
        expectClose(sut.carry(Point(x: 100, y: 25)), Point(x: 50, y: 75))
    }

    @Test("only the ratio of the scales and the difference of the rotations move anything")
    func readsScaleAndRotationRelatively() {
        // Given
        let sample = ClipMotionSample(time: 2, position: Point(x: 80, y: 40), scale: 3, rotation: 40)
        let halved = ClipMotionSample(time: 1, position: Point(x: 50, y: 25), scale: 1, rotation: -20)
        let scaled = ClipMotionSample(time: 2, position: Point(x: 80, y: 40), scale: 1.5, rotation: 10)

        // When
        let sut = Similarity(from: reference, to: sample)

        // Then
        let other = Similarity(from: halved, to: scaled)
        for point in [Point(x: 50, y: 25), Point(x: 100, y: -30), Point(x: -7, y: 61)] {
            expectClose(sut.carry(point), other.carry(point))
        }
    }

    @Test("bringing a point or a rectangle back through the motion undoes carrying it")
    func bringsBack() {
        // Given
        let sut = Similarity(from: reference, to: ClipMotionSample(time: 2, position: Point(x: 30, y: 70), scale: 4, rotation: -30))
        let point = Point(x: 13, y: -7)
        let rectangle = Rectangle(x: 10, y: 20, width: 30, height: 40)

        // When
        let brought = sut.bringBack(sut.carry(point))
        let back = sut.bringBack(sut.carry(rectangle))

        // Then
        expectClose(brought, point)
        expectClose(back.center, rectangle.center)
        #expect(abs(back.width - 30) < 1e-9 && abs(back.height - 40) < 1e-9)
    }

    @Test("a rectangle is carried with its centre and scaled, keeping its shape in the space the motion turns")
    func carriesRectangle() {
        // Given
        let sut = Similarity(from: reference, to: ClipMotionSample(time: 2, position: Point(x: 50, y: 25), scale: 4, rotation: 100))

        // When
        let carried = sut.carry(Rectangle(x: 40, y: 20, width: 20, height: 10))

        // Then
        expectClose(carried.center, Point(x: 50, y: 25))
        #expect(abs(carried.width - 40) < 1e-9 && abs(carried.height - 20) < 1e-9)
    }

    @Test("the upright motion keeps the translation and the scale and leaves out the turn, as a crop takes it")
    func keepsUpright() {
        // Given
        let sut = Similarity(from: reference, to: ClipMotionSample(time: 2, position: Point(x: 150, y: 35), scale: 4, rotation: 35))

        // When
        let upright = sut.upright

        // Then
        #expect(upright.rotation == 0)
        #expect(abs(upright.scale - 2) < 1e-12)
        expectClose(upright.carry(Point(x: 50, y: 25)), sut.carry(Point(x: 50, y: 25)))
        expectClose(upright.carry(Point(x: 60, y: 25)), Point(x: 170, y: 35))
    }

    // MARK: - Private
    private func expectClose(
        _ point: Point,
        _ expected: Point,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(abs(point.x - expected.x) < 1e-9, "\(point) is not \(expected)", sourceLocation: sourceLocation)
        #expect(abs(point.y - expected.y) < 1e-9, "\(point) is not \(expected)", sourceLocation: sourceLocation)
    }
}
