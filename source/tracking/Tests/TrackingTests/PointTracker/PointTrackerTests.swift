//
//  PointTrackerTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/16/26.
//

import Foundation
import Testing
@testable import Tracking

@Suite("PointTracker Tests")
struct PointTrackerTests {
    // MARK: - Property
    // How far a tracked rectangle's centre may lie from the drawn one's, in media pixels, for a box moved by whole
    // pixels and for a line of text drawn anti-aliased at fractions of a pixel, and how far its width and height may be
    // from the drawn ones, as a fraction.
    private let boxCentreTolerance = 0.01
    private let lineCentreTolerance = 1.0
    private let sizeTolerance = 0.003
    private let times = (0..<16).map { Double($0) / 30 }
    private let end = 16.0 / 30

    // MARK: - Initializer
    // MARK: - Test
    @Test("a box moving across the frames is tracked both ways from its frame, each frame's confidence its match's")
    func tracksMovingBox() throws {
        // Given
        let media = video { index in box(at: index) }
        let sut = PointTracker()

        // When
        let frames = try sut.track(Quad(box(at: 10)), in: media, atMediaTime: times[10], over: 0...end)

        // Then
        #expect(frames.map(\.time) == times)
        for (index, frame) in frames.enumerated() {
            #expect(isNear(frame.quad, box(at: index), within: boxCentreTolerance), "frame \(index): \(frame.quad)")
        }
        #expect(frames[10].confidence == 1)
        #expect(frames.allSatisfy { (PointTracker.lostCorrelation...1).contains($0.confidence) })
    }

    @Test("a box that disappears is lost at that frame, in that direction")
    func losesBoxWhereItDisappears() throws {
        // Given
        let media = video { index in (5..<13).contains(index) ? box(at: index) : nil }
        let sut = PointTracker()

        // When
        let frames = try sut.track(Quad(box(at: 10)), in: media, atMediaTime: times[10], over: 0...end)

        // Then
        #expect(frames.map(\.time) == Array(times[5..<13]))
    }

    @Test("only the frames whose media times lie in the range are tracked, and the target's frame")
    func tracksOverRange() throws {
        // Given
        let media = video { index in box(at: index) }
        let sut = PointTracker()

        // When
        let frames = try sut.track(
            Quad(box(at: 10)),
            in: media,
            atMediaTime: times[10] + 0.01,
            over: times[8]...times[13]
        )

        // Then
        #expect(frames.map(\.time) == Array(times[8...13]))
    }

    @Test("a long line of text scrolling up is tracked in place, its size kept")
    func tracksLongLine() throws {
        // Given
        var lines: [Rectangle] = []
        let media = PictureList(size: Size(width: 720, height: 1280), frameTimes: times) { canvas, index in
            canvas.fill(red: 255, green: 255, blue: 255)
            let line = canvas.draw("Send message to Jineun", font: "Helvetica", size: 40, x: 120, y: 900 - 7 * Double(index))
            if lines.count == index { lines.append(line) }
        }
        let sut = PointTracker()

        // When
        let frames = try sut.track(Quad(lines[10]), in: media, atMediaTime: times[10], over: 0...end)

        // Then
        #expect(frames.map(\.time) == times)
        for (index, frame) in frames.enumerated() {
            #expect(isNear(frame.quad, lines[index], within: lineCentreTolerance), "frame \(index): \(frame.quad)")
        }
    }

    @Test("a line of text speeding up, faster each frame than a region reaches, is tracked by the move it keeps")
    func tracksSpeedingLine() throws {
        // Given
        var lines: [Rectangle] = []
        let media = PictureList(size: Size(width: 720, height: 1280), frameTimes: times) { canvas, index in
            canvas.fill(red: 255, green: 255, blue: 255)
            let y = 1100 - 2 * Double(index * index)
            let line = canvas.draw("Send message to Jineun", font: "Helvetica", size: 40, x: 120, y: y)
            if lines.count == index { lines.append(line) }
        }
        let sut = PointTracker()

        // When
        let frames = try sut.track(Quad(lines[10]), in: media, atMediaTime: times[10], over: 0...end)

        // Then
        #expect(frames.map(\.time) == times)
        for (index, frame) in frames.enumerated() {
            #expect(isNear(frame.quad, lines[index], within: lineCentreTolerance), "frame \(index): \(frame.quad)")
        }
    }

    @Test("a line of text among others, all zooming in about one point, is tracked in its scale both ways")
    func tracksZoom() throws {
        // Given
        let texts = ["Account 3333-01-2345678", "Send message to Jineun", "Balance 1,234,567 KRW"]
        let focal = (x: 300.0, y: 600.0)
        var lines: [Rectangle] = []
        let media = PictureList(size: Size(width: 720, height: 1280), frameTimes: times) { canvas, index in
            canvas.fill(red: 255, green: 255, blue: 255)
            let scale = 1 + 0.01 * Double(index)
            for (row, text) in texts.enumerated() {
                let line = canvas.draw(
                    text,
                    font: "Helvetica",
                    size: 40 * scale,
                    x: focal.x + (100 - focal.x) * scale,
                    y: focal.y + (630 + 70 * Double(row) - focal.y) * scale
                )
                if row == 1, lines.count == index { lines.append(line) }
            }
        }
        let sut = PointTracker()

        // When
        let frames = try sut.track(Quad(lines[10]), in: media, atMediaTime: times[10], over: 0...end)

        // Then
        #expect(frames.map(\.time) == times)
        for (index, frame) in frames.enumerated() {
            #expect(isNear(frame.quad, lines[index], within: lineCentreTolerance), "frame \(index): \(frame.quad)")
        }
    }

    @Test(
        "a turning target is tracked in its corners and its turn, clockwise positive",
        arguments: [
            RotationCase(scene: .line, degreesPerFrame: 3, frameCount: 16, growth: 1.3, cornerTolerance: 1, angleTolerance: 0.15),
            RotationCase(scene: .line, degreesPerFrame: -3, frameCount: 16, growth: 1, cornerTolerance: 1, angleTolerance: 0.15),
            RotationCase(scene: .patch, degreesPerFrame: 3, frameCount: 16, growth: 1.3, cornerTolerance: 1, angleTolerance: 0.5),
            RotationCase(scene: .patch, degreesPerFrame: 8, frameCount: 7, growth: 1, cornerTolerance: 1.5, angleTolerance: 1.2)
        ]
    )
    func tracksTurn(rotation: RotationCase) throws {
        // Given
        let (media, target, truth) = try turningVideo(rotation)
        let sut = PointTracker()

        // When
        let frames = try sut.track(target, in: media, atMediaTime: 0, over: 0...1)

        // Then
        #expect(frames.count == rotation.frameCount)
        for (index, frame) in frames.enumerated() {
            let motion = TrackMotion(from: target.corners, to: frame.quad.corners)
            let corner = zip(frame.quad.corners, truth[index].corners).map { distance($0, $1) }.max() ?? 0
            #expect(corner <= rotation.cornerTolerance, "frame \(index): corner \(corner) px")
            #expect(
                abs(motion.rotation - rotation.angle(at: index)) <= rotation.angleTolerance,
                "frame \(index): rotation \(motion.rotation)"
            )
        }
    }

    @Test("a line turning a quarter turn clockwise ends with its top edge pointing down and a motion of 90 degrees")
    func tracksQuarterTurn() throws {
        // Given
        let rotation = RotationCase(scene: .line, degreesPerFrame: 3, frameCount: 31, growth: 1, cornerTolerance: 1, angleTolerance: 0.05)
        let (media, target, truth) = try turningVideo(rotation)
        let sut = PointTracker()

        // When
        let frames = try sut.track(target, in: media, atMediaTime: 0, over: 0...2)

        // Then
        let last = try #require(frames.last)
        #expect(frames.count == 31)
        #expect(zip(last.quad.corners, truth[30].corners).allSatisfy { distance($0, $1) <= rotation.cornerTolerance })
        #expect(abs(last.quad.topRight.x - last.quad.topLeft.x) < 0.5)
        #expect(last.quad.topRight.y > last.quad.topLeft.y)
        #expect(abs(TrackMotion(from: target.corners, to: last.quad.corners).rotation - 90) <= rotation.angleTolerance)
    }

    // MARK: - Private
    // A box with a pattern that does not repeat, 8 pixels further right on each frame.
    private func box(at index: Int) -> Rectangle {
        Rectangle(x: 80 + Double(index) * 8, y: 120, width: 96, height: 96)
    }

    // The pictures of the frames `times`, whose frame i shows the box `boxes(i)` gives, if any, over a still background.
    private func video(boxes: @escaping (Int) -> Rectangle?) -> PictureList {
        let size = Size(width: 640, height: 360)

        return PictureList(size: size, frameTimes: times) { canvas, index in
            canvas.fill(red: 90, green: 110, blue: 130)
            for column in 0..<8 {
                let x = Double(column) * 80 + 20
                canvas.fill(Rectangle(x: x, y: 300, width: 40, height: 30), red: 60, green: 70, blue: 80)
            }
            guard let box = boxes(index) else { return }
            canvas.fill(box, red: 240, green: 200, blue: 40)
            for row in 0..<4 {
                for column in 0..<4 where 0b1011_0110_0101_1100 >> (row * 4 + column) & 1 == 1 {
                    let x = box.x + Double(column) * 24
                    let y = box.y + Double(row) * 24
                    canvas.fill(Rectangle(x: x, y: y, width: 24, height: 24), red: 20, green: 20, blue: 20)
                }
            }
        }
    }

    // 640 x 360 pictures whose frame i shows the scene turned `angle(at: i)` degrees clockwise and scaled from 1 to
    // `growth` about the picture's centre, the target as drawn on frame 0, and where its corners are on each frame.
    private func turningVideo(_ rotation: RotationCase) throws -> (media: PictureList, target: Quad, truth: [Quad]) {
        let centre = Point(x: 320, y: 180)
        let frameTimes = (0..<rotation.frameCount).map { Double($0) / 30 }
        var drawn: Rectangle?
        let media = PictureList(size: Size(width: 640, height: 360), frameTimes: frameTimes) { canvas, index in
            let rectangle = rotation.scene.draw(
                on: canvas,
                turned: rotation.angle(at: index),
                scaled: rotation.scale(at: index),
                about: centre
            )
            if drawn == nil { drawn = rectangle }
        }
        let target = Quad(try #require(drawn))
        let truth = (0..<rotation.frameCount).map { index in
            target.applying(rotation.similarity(at: index, about: centre))
        }

        return (media, target, truth)
    }

    // The quad's centroid against the rectangle's centre, within `centreTolerance`, and its mean side lengths against
    // the rectangle's width and height.
    private func isNear(
        _ found: Quad,
        _ drawn: Rectangle,
        within centreTolerance: Double
    ) -> Bool {
        let centroid = found.centroid
        let width = (distance(found.topLeft, found.topRight) + distance(found.bottomLeft, found.bottomRight)) / 2
        let height = (distance(found.topLeft, found.bottomLeft) + distance(found.topRight, found.bottomRight)) / 2
        let centres = [(centroid.x, drawn.x + drawn.width / 2), (centroid.y, drawn.y + drawn.height / 2)]
        let sizes = [(width, drawn.width), (height, drawn.height)]

        return centres.allSatisfy { abs($0 - $1) <= centreTolerance }
            && sizes.allSatisfy { abs($0 / $1 - 1) <= sizeTolerance }
    }

    private func distance(
        _ point: Point,
        _ other: Point
    ) -> Double {
        hypot(other.x - point.x, other.y - point.y)
    }
}
