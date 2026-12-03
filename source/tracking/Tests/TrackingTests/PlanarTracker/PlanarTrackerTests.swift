//
//  PlanarTrackerTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/22/26.
//

import Foundation
import Testing
@testable import Tracking

@Suite("PlanarTracker Tests")
struct PlanarTrackerTests {
    // MARK: - Property
    private let size = Size(width: 640, height: 360)
    private let focal = 600.0
    private let frameCount = 40
    private let end = 40.0 / 30
    private let posterSize = Size(width: 400, height: 280)
    // The target in the poster's pixels, 210 x 135 media pixels where the poster is seen at its own size.
    private let target = Quad(Rectangle(x: 60, y: 50, width: 280, height: 180))
    private let poster = GreyTexture.poster(width: 400, height: 280, seed: 7)
    private let background = GreyTexture.poster(width: 640, height: 360, seed: 31)

    // MARK: - Initializer
    // MARK: - Test
    @Test("the test media draws the poster where its corners are placed, to the pixel")
    func drawsPosterAtPlacement() {
        // Given
        let placed = Quad(Rectangle(x: 100, y: 40, width: 400, height: 280))
        let shifted = Quad(Rectangle(x: 105, y: 43, width: 400, height: 280))
        let sut = PlaneMovie(size: size, poster: poster, background: background) {
            $0 == 0 ? placed : shifted
        }

        // When
        let first = sut.picture(at: 0)
        let second = sut.picture(at: 1)

        // Then
        var largest: Float = 0
        for y in 41..<319 {
            for x in 101..<499 {
                largest = max(largest, abs(first[y * 640 + x] - second[(y + 3) * 640 + x + 5]))
            }
        }
        #expect(largest == 0)
    }

    @Test(
        "a target drawn still, or moved by whole pixels, and read as drawn is tracked with no error",
        arguments: [(0.0, 0.0), (4, 2)]
    )
    func tracksDrawnTarget(step: (x: Double, y: Double)) throws {
        // Given
        let count = 16
        let placement = { (index: Int) in
            Quad(Rectangle(x: 120 + step.x * Double(index), y: 40 + step.y * Double(index), width: 400, height: 280))
        }
        let movie = PlaneMovie(size: size, poster: poster, background: background, placement: placement)
        let frameTimes = (0..<count).map { Double($0) / 30 }
        let media = PictureList(frameTimes: frameTimes, values: (0..<count).map { movie.picture(at: $0) }, width: 640, height: 360)
        let truth = try (0..<count).map { try corners(of: target, at: placement($0)) }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(truth[0], in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.map(\.time) == frameTimes)
        let errors = zip(frames, truth).map { error(of: $0.quad, from: $1) }
        #expect(errors.allSatisfy { $0 <= 0.001 }, "\(errors)")
    }

    @Test(
        "a target on a moving plane is tracked in its corners, from its frame both ways",
        arguments: [
            PlaneCase(motion: .translation, start: 20, tolerance: 0.25),
            PlaneCase(motion: .swing, start: 0, tolerance: 0.25),
            PlaneCase(motion: .zoomIn, start: 0, tolerance: 0.35),
            PlaneCase(motion: .zoomOut, start: 0, tolerance: 0.55),
            PlaneCase(motion: .rotation, start: 0, tolerance: 0.25),
            PlaneCase(motion: .offAxisTurn, start: 0, tolerance: 0.35)
        ]
    )
    func tracksPlane(plane: PlaneCase) throws {
        // Given
        let placement = { index in plane.motion.pose(at: index, of: frameCount).corners(of: posterSize, focal: focal, on: size) }
        let media = video(poster: poster, placement: placement)
        let truth = try (0..<frameCount).map { try corners(of: target, at: placement($0)) }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(
            truth[plane.start],
            in: media,
            atMediaTime: media.frameTimes[plane.start],
            over: 0...end
        )

        // Then
        #expect(frames.map(\.time) == media.frameTimes)
        let errors = zip(frames, truth).map { error(of: $0.quad, from: $1) }
        for (index, error) in errors.enumerated() {
            #expect(error <= plane.tolerance, "frame \(index): corner \(error) px")
        }
    }

    @Test(
        "a bar growing over the target is held while it covers a quarter, its confidence falling, and the target lost before it covers two fifths",
        arguments: zip([PlaneMotion.nod, .swing], [BarEdge.left, .top])
    )
    func losesCoveredTarget(motion: PlaneMotion, edge: BarEdge) throws {
        // Given
        let placement = { index in motion.pose(at: index, of: frameCount).corners(of: posterSize, focal: focal, on: size) }
        let truth = try (0..<frameCount).map { try corners(of: target, at: placement($0)) }
        // The share of the target's bounds the bar covers on each frame, from `edge`.
        let cover = (0..<frameCount).map { index in max(0, Double(index - 4) * 0.02) }
        let media = video(poster: poster, placement: placement) { index in
            edge.bar(covering: cover[index], of: truth[index])
        }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(truth[0], in: media, atMediaTime: 0, over: 0...end)

        // Then
        #expect(cover[frames.count - 1] >= 0.25)
        #expect(frames.count < frameCount && cover[frames.count] <= 0.4)
        #expect(try #require(frames.last).confidence < 0.8)
        for (index, (frame, corners)) in zip(frames, truth).enumerated() {
            let error = error(of: frame.quad, from: corners)
            #expect(error <= 0.45, "frame \(index): corner \(error) px")
        }
    }

    @Test(
        "a target whose sides lie on a drawn card's border, moved by parts of a pixel, is tracked in its corners",
        arguments: [0.0, 2, 4, 12]
    )
    func tracksTargetOnDrawnEdge(inset: Double) throws {
        // Given
        let media = cardVideo(border: 4)
        let truth = cardTruth(inset: inset)
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(truth[10], in: media, atMediaTime: media.frameTimes[10], over: 0...2)

        // Then
        #expect(frames.map(\.time) == media.frameTimes)
        for (index, (frame, corners)) in zip(frames, truth).enumerated() {
            let error = error(of: frame.quad, from: corners)
            #expect(error <= 0.6, "frame \(index): corner \(error) px")
        }
    }

    @Test(
        "a target at or just inside a drawn card's border of one pixel stays on the card over every frame",
        arguments: [0.0, 1], [5, 30]
    )
    func keepsTargetBesideThinBorder(
        inset: Double,
        start: Int
    ) throws {
        // Given
        let media = cardVideo(border: 1, samples: 12)
        let truth = cardTruth(inset: inset)
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(truth[start], in: media, atMediaTime: media.frameTimes[start], over: 0...2)

        // Then
        #expect(frames.map(\.time) == media.frameTimes)
        for (index, (frame, corners)) in zip(frames, truth).enumerated() {
            let error = error(of: frame.quad, from: corners)
            #expect(error <= 0.6, "frame \(index): corner \(error) px")
        }
    }

    @Test(
        "a target whose detail lies in its middle, far from its corners, keeps its corners near the card's",
        arguments: [5, 30]
    )
    func keepsCornersOfTargetWithDetailInMiddle(start: Int) throws {
        // Given
        let media = cardVideo(border: 1, samples: 12)
        let truth = cardTruth(inset: 2)
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(truth[start], in: media, atMediaTime: media.frameTimes[start], over: 0...2)

        // Then
        #expect(frames.map(\.time) == media.frameTimes)
        for (index, (frame, corners)) in zip(frames, truth).enumerated() {
            let error = error(of: frame.quad, from: corners)
            #expect(error <= 2.5, "frame \(index): corner \(error) px")
        }
    }

    @Test("a target moved by over a hundred pixels in one frame is tracked with no error")
    func tracksFarMovedTarget() throws {
        // Given
        let placement = { (index: Int) in
            Quad(Rectangle(x: index == 0 ? 120 : 220, y: index == 0 ? 40 : 70, width: 400, height: 280))
        }
        let movie = PlaneMovie(size: size, poster: poster, background: background, placement: placement)
        let frameTimes = [0, 1.0 / 30]
        let media = PictureList(frameTimes: frameTimes, values: [movie.picture(at: 0), movie.picture(at: 1)], width: 640, height: 360)
        let truth = try [0, 1].map { try corners(of: target, at: placement($0)) }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(truth[0], in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.map(\.time) == frameTimes)
        let last = try #require(frames.last)
        #expect(error(of: last.quad, from: truth[1]) <= 0.001)
    }

    @Test("a row of a list scrolled past half the rows' spacing in one frame is tracked where it lies, not on the next row")
    func tracksScrolledRow() throws {
        // Given
        let list = ScrolledList(spacing: 70, isRepeating: false)
        let offsets = [0.0, 50]
        let media = PictureList(size: size, frameTimes: [0, 1.0 / 30]) { canvas, index in
            list.draw(on: canvas, scrolledBy: offsets[index])
        }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(Quad(list.row(2, scrolledBy: 0)), in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.map(\.time) == media.frameTimes)
        #expect(frames.allSatisfy { $0.confidence > 0.95 })
        let last = try #require(frames.last)
        #expect(error(of: last.quad, from: Quad(list.row(2, scrolledBy: 50))) <= 0.1)
    }

    @Test(
        "a row of a list whose rows are drawn the same is tracked where the prediction puts it, still or scrolled steadily, with the confidence the prediction's first miss leaves",
        arguments: [0.0, 15]
    )
    func tracksRowOfRepeatingList(step: Double) throws {
        // Given
        let list = ScrolledList(spacing: 70, isRepeating: true)
        let offsets = (0..<8).map { Double($0) * step }
        let media = PictureList(size: size, frameTimes: offsets.indices.map { Double($0) / 30 }) { canvas, index in
            list.draw(on: canvas, scrolledBy: offsets[index])
        }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(Quad(list.row(2, scrolledBy: 0)), in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.map(\.time) == media.frameTimes)
        let errors = zip(frames, offsets).map { frame, offset in
            error(of: frame.quad, from: Quad(list.row(2, scrolledBy: offset)))
        }
        #expect(errors.allSatisfy { $0 <= 0.1 }, "errors \(errors)")
        // The frame after the target's own is predicted still, so the prediction misses it by one step.
        let confidences = frames.dropFirst().map(\.confidence)
        #expect(frames[0].confidence == 1)
        #expect(confidences.allSatisfy { abs($0 - (1 - 2 * step / 70)) < 0.01 }, "confidences \(confidences)")
    }

    @Test("a row of a list whose rows are drawn the same that moves off the prediction is tracked with the confidence its distance from the prediction leaves")
    func tracksRowOfRepeatingListOffPrediction() throws {
        // Given
        let list = ScrolledList(spacing: 70, isRepeating: true)
        let offsets = [0.0, 0, 30]
        let media = PictureList(size: size, frameTimes: offsets.indices.map { Double($0) / 30 }) { canvas, index in
            list.draw(on: canvas, scrolledBy: offsets[index])
        }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(Quad(list.row(2, scrolledBy: 0)), in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.map(\.time) == media.frameTimes)
        let last = try #require(frames.last)
        #expect(error(of: last.quad, from: Quad(list.row(2, scrolledBy: 30))) <= 0.1)
        #expect(abs(last.confidence - (1 - 2 * 30.0 / 70)) < 0.01)
    }

    @Test(
        "a row of a list whose rows are drawn the same is tracked while it is in the picture, and holds no confidence from the frame it is taken on the row below",
        arguments: [20.0, 30]
    )
    func tracksRowOfRepeatingListLeavingPicture(step: Double) throws {
        // Given
        let list = ScrolledList(spacing: 130, isRepeating: true)
        let offsets = (0..<20).map { Double($0) * step }
        let media = PictureList(size: size, frameTimes: offsets.indices.map { Double($0) / 30 }) { canvas, index in
            list.draw(on: canvas, scrolledBy: offsets[index])
        }
        let row = { (offset: Double) in Quad(Rectangle(x: 10, y: 260 - offset, width: 620, height: 110)) }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(row(0), in: media, atMediaTime: 0, over: 0...1)

        // Then
        let errors = zip(frames, offsets).map { frame, offset in error(of: frame.quad, from: row(offset)) }
        let off = try #require(errors.firstIndex { $0 > 0.1 })
        #expect(offsets[off] > 260, "taken off the row at offset \(offsets[off])")
        #expect(frames[..<off].allSatisfy { $0.confidence > 0.65 })
        #expect(frames[off...].allSatisfy { $0.confidence == 0 })
    }

    @Test("a row of a list scrolled beyond the search's reach is lost or taken with a confidence below 0.75")
    func doubtsRowScrolledBeyondReach() throws {
        // Given
        let list = ScrolledList(spacing: 70, isRepeating: false)
        let offsets = [0.0, 150]
        let media = PictureList(size: size, frameTimes: [0, 1.0 / 30]) { canvas, index in
            list.draw(on: canvas, scrolledBy: offsets[index])
        }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(Quad(list.row(4, scrolledBy: 0)), in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.dropFirst().allSatisfy { $0.confidence < 0.75 })
    }

    @Test("a drawn card that jumps further than it is followed is lost there, not found on the flat part of the frame")
    func losesJumpedTarget() throws {
        // Given
        let count = 12
        let jump = 6
        let card = GreyTexture.card(width: 132, height: 92, border: 1)
        let flat = GreyTexture(width: 640, height: 360, values: [Float](repeating: 0.14, count: 640 * 360))
        let placement = { (index: Int) in
            Quad(Rectangle(x: 82 + 4 * Double(index) + (index < jump ? 0 : 240), y: 205, width: 132, height: 92))
        }
        let movie = PlaneMovie(size: size, poster: card, background: flat, placement: placement)
        let frameTimes = (0..<count).map { Double($0) / 30 }
        let media = PictureList(frameTimes: frameTimes, values: (0..<count).map { movie.picture(at: $0) }, width: 640, height: 360)
        let truth = (0..<count).map { index in
            let corner = placement(index).topLeft
            return Quad(Rectangle(x: corner.x + 12, y: corner.y + 12, width: 108, height: 68))
        }
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(truth[0], in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.map(\.time) == Array(frameTimes[..<jump]))
    }

    @Test("a target of one flat grey is lost on the first frame after its own")
    func losesFlatTarget() throws {
        // Given
        let screen = GreyTexture.screen(width: 400, height: 280, bezel: 30)
        let placement = { index in
            PlaneMotion.translation.pose(at: index, of: frameCount).corners(of: posterSize, focal: focal, on: size)
        }
        let media = video(poster: screen, placement: placement)
        let inside = try corners(of: Quad(Rectangle(x: 40, y: 40, width: 320, height: 200)), at: placement(10))
        let sut = PlanarTracker()

        // When
        let frames = try sut.track(inside, in: media, atMediaTime: media.frameTimes[10], over: 0...end)

        // Then
        #expect(frames.map(\.time) == [media.frameTimes[10]])
    }

    // MARK: - Private
    // The pictures of `frameCount` frames at 30 a second of `poster` placed at `placement(i)` over the background,
    // under the bar at `occluder(i)`.
    private func video(
        poster: GreyTexture,
        placement: @escaping (Int) -> Quad,
        occluder: @escaping (Int) -> Rectangle? = { _ in nil }
    ) -> PictureList {
        let frameTimes = (0..<frameCount).map { Double($0) / 30 }
        let movie = PlaneMovie(size: size, poster: poster, background: background, placement: placement, occluder: occluder)
        let values = (0..<frameCount).map { movie.picture(at: $0) }

        return PictureList(frameTimes: frameTimes, values: values, width: Int(size.width), height: Int(size.height))
    }

    // Forty frames at 30 a second of a drawn card of 132 by 92 pixels with a border of `border`, moved 4 pixels right
    // and 8/15 of a pixel up each frame over one flat grey.
    private func cardVideo(
        border: Int,
        samples: Int = 3
    ) -> PictureList {
        let card = GreyTexture.card(width: 132, height: 92, border: border)
        let flat = GreyTexture(width: 640, height: 360, values: [Float](repeating: 0.14, count: 640 * 360))
        let movie = PlaneMovie(
            size: size,
            poster: card,
            background: flat,
            placement: { index in
                Quad(Rectangle(
                    x: 82 + 4 * Double(index),
                    y: 205 + 1.0 / 3 - 8.0 / 15 * Double(index),
                    width: 132,
                    height: 92
                ))
            },
            samples: samples
        )

        return PictureList(
            frameTimes: (0..<40).map { Double($0) / 30 },
            values: (0..<40).map { movie.picture(at: $0) },
            width: 640,
            height: 360
        )
    }

    // The card of `cardVideo(border:)` on each frame, `inset` pixels in from each of its sides.
    private func cardTruth(inset: Double) -> [Quad] {
        (0..<40).map { index in
            Quad(Rectangle(
                x: 82 + 4 * Double(index) + inset,
                y: 205 + 1.0 / 3 - 8.0 / 15 * Double(index) + inset,
                width: 132 - 2 * inset,
                height: 92 - 2 * inset
            ))
        }
    }

    // Where the corners of `quad`, in the poster's pixels, lie when the poster's corners lie at `placement`.
    private func corners(
        of quad: Quad,
        at placement: Quad
    ) throws -> Quad {
        let posterRectangle = Quad(Rectangle(x: 0, y: 0, width: posterSize.width, height: posterSize.height))
        let homography = try #require(Homography(from: posterRectangle, to: placement))

        return try #require(homography.apply(to: quad))
    }

    // The largest distance between corners of the same order.
    private func error(
        of found: Quad,
        from truth: Quad
    ) -> Double {
        zip(found.corners, truth.corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
    }
}
