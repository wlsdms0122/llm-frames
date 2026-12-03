//
//  ResolveEndToEndTests.swift
//  FramesTests
//
//  Created by JSilver on 11/16/26.
//

import CoreText
import Foundation
import FramesAVFoundation
import FramesCoreText
import FramesTestMedia
import Testing

@testable import Frames

// Serialized, so that the tests running at once read far fewer files with AVFoundation than the 64 at once at which its
// reads stop finishing (FRAMES-21 Notes).
@Suite("Resolve End To End Tests", .serialized, .ownThread)
struct ResolveEndToEndTests {
    // MARK: - Property
    // How far a value carried by motion data written from what was drawn may lie from what was drawn, in pixels: the
    // rounding of the arithmetic that carries it.
    private let tolerance = 1e-6
    private let times = TurnedMovie.frameTimes
    private let decoder = AVFoundationDecoder()

    // MARK: - Initializer
    // MARK: - Test
    @Test("a sequence on generated media resolves through the real decoder and shaper, with motion data of the line drawn on each frame")
    func resolvesOnRealProviders() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let packs = try TemporaryDirectory()
        let (document, drawn) = try await screenDocument(in: directory)
        let sut = planner(packs: packs)

        // When
        let plan = try sut.plan(document)

        // Then
        #expect(plan.clips[0].appearance.shape?.geometry.area == .value(.rectangle(drawn[0])))

        let motion = try #require(plan.clips[0].motion?.motion)
        let samples = motion.spans.flatMap(\.samples)
        #expect(motion.spans.count == 1)
        #expect(!motion.hasQuads)
        #expect(samples.map(\.time) == times)
        for (index, sample) in samples.enumerated() {
            let moved = sample.position.y - motion.reference.position.y
            let drift = drawn[index].center.y - drawn[0].center.y
            let along = sample.position.x - motion.reference.position.x
            #expect(abs(moved - drift) <= tolerance, "frame \(index) moved \(moved), drawn \(drift)")
            #expect(abs(along) <= tolerance, "frame \(index) moved \(along) along the line")
        }

        let title = try #require(plan.clips[1].title?.layout)
        #expect(title.runs.map(\.face.name) == ["AppleSDGothicNeo-Bold", "HelveticaNeue-Bold", "AppleSDGothicNeo-Bold"])
        #expect(title.runs.allSatisfy { FileManager.default.fileExists(atPath: $0.face.file) })
        #expect(title.runs.flatMap(\.glyphs).count == "결제 완료".unicodeScalars.count)
    }

    // The first line holds a bold run at 48 and a regular one at 36, the second only the regular run, and the role
    // style's lines lie 45 apart, 1.25 times its size.
    @Test("a title of runs in two faces is set by the real shaper on shared baselines, in a box of first ascent plus last descent")
    func setsRunsInTwoFaces() throws {
        // Given
        let packs = try TemporaryDirectory()
        let document = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1920, 1080] },
              "theme": { "styles": { "name": { "size": 48, "weight": "bold" }, "role": { "size": 36 } } },
              "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ],
              "clips": [ { "at": [0, 1], "kind": "title", "text": [ { "text": "Ana", "style": "name" }, { "text": " Ruiz\nDirector" } ],
                           "style": "role", "position": [400, 225] } ] }
            """#)
        let sut = planner(packs: packs)

        // When
        let plan = try sut.plan(document)

        // Then
        let title = try #require(plan.clips[0].title?.layout)
        #expect(title.runs.map(\.face.name) == ["HelveticaNeue-Bold", "HelveticaNeue", "HelveticaNeue"])
        #expect(title.runs.map(\.size) == [48, 36, 36])
        #expect(title.runs.map { $0.glyphs.count } == [3, 5, 8])

        let bold = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 48, nil)
        let regular = CTFontCreateWithName("HelveticaNeue" as CFString, 36, nil)
        let baseline = Double(max(CTFontGetAscent(bold), CTFontGetAscent(regular)))
        let ys = title.runs.map { Set($0.glyphs.map(\.y)) }
        #expect(ys[0] == ys[1])
        #expect(ys[0].count == 1 && ys[2].count == 1)
        #expect(abs((ys[0].first ?? 0) - baseline) < 1e-9)
        #expect(abs((ys[2].first ?? 0) - (baseline + 45)) < 1e-9)
        #expect(abs(title.size.height - (baseline + 45 + Double(CTFontGetDescent(regular)))) < 1e-9)
    }

    @Test("a resolved sequence reads back as it was written, and its box with motion follows the line on every frame")
    func evaluatesWhatItReadsBack() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let packs = try TemporaryDirectory()
        let (document, drawn) = try await screenDocument(in: directory)
        let plan = try planner(packs: packs).plan(document)
        let resolved = try ResolvedSequence(plan: plan, hashes: FileHasher())
        let sut = Evaluator()

        // When
        let text = ResolvedDocumentWriter().write(resolved)
        let read = try ResolvedDocumentReader().read(text)
        let boxes = try times.map { time in try box(in: sut.displayList(of: read, at: time)) }

        // Then
        #expect(read == resolved)
        #expect(ResolvedDocumentWriter().write(read) == text)
        for (index, box) in boxes.enumerated() {
            let moved = box.center.y - boxes[0].center.y
            let drift = drawn[index].center.y - drawn[0].center.y
            #expect(abs(moved - drift) <= tolerance, "frame \(index) box moved \(moved), drawn \(drift)")
            #expect(abs(box.center.x - boxes[0].center.x) <= tolerance, "frame \(index) box moved along the line")
        }
    }

    @Test("a corner pin moved by the motion data of a poster turning in perspective lies on the poster's projected corners")
    func pinsCornersOnPlanarMotion() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let packs = try TemporaryDirectory()
        let file = directory.file("poster.mov")
        let size = Size(width: 640, height: 360)
        let posterSize = Size(width: 400, height: 280)
        let frameCount = 30
        let placement = { (index: Int) in
            let progress = Double(index) / Double(frameCount - 1)
            let pose = PlanePose(
                x: -40 + 80 * progress,
                distance: 900 - 100 * progress,
                yaw: -25 + 50 * progress,
                pitch: 8 * sin(2 * .pi * progress)
            )

            return pose.corners(of: posterSize, focal: 600, on: size)
        }
        try await PlaneMovie(
            size: size,
            frameTimes: (0..<frameCount).map { Double($0) / 30 },
            end: Double(frameCount) / 30,
            poster: GreyTexture.poster(width: 400, height: 280, seed: 7),
            background: GreyTexture.poster(width: 640, height: 360, seed: 31),
            placement: placement
        )
        .write(to: file)
        // The pin's corners in the poster's pixels, carried on each frame by the homography that places the poster.
        let pinned = Quad(Rectangle(x: 60, y: 50, width: 280, height: 180))
        let posterRectangle = Quad(Rectangle(x: 0, y: 0, width: posterSize.width, height: posterSize.height))
        let truth = try (0..<frameCount).map { index in
            let homography = try #require(Homography(from: posterRectangle, to: placement(index)))
            return try #require(homography.apply(to: pinned))
        }
        let corners = truth[0].corners.map { "[\($0.x), \($0.y)]" }.joined(separator: ", ")
        // The motion data holds the poster's quad on each frame, whose homography carries the corner pin.
        let motion = (0..<frameCount)
            .map { index in ClipMotionSample(time: Double(index) / 30, quad: placement(index)) }
            .motionData(time: 0)
        let document = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [640, 360], "fps": 30 },
              "storyline": [ { "id": "poster", "kind": "media", "media": "\#(file)", "connected": [
                { "id": "card", "kind": "rect", "fill": "#FF0000", "width": 100, "height": 50, "parent": "poster",
                  "cornerPin": [\#(corners)], "motion": \#(motion) } ] } ] }
            """#)
        let resolved = try ResolvedSequence(
            plan: try planner(packs: packs).plan(document),
            hashes: FileHasher()
        )
        let sut = EvaluationReporter()

        // When
        let frames = [0, 10, 20, 29]
        let reports = try frames.map { index in try sut.report(of: resolved, at: (Double(index) + 0.5) / 30) }

        // Then
        for (index, report) in zip(frames, reports) {
            let item = report.items.first { $0.origin?.id == "card" && $0.cornerPins != nil }
            let cornerPins = try #require(item?.cornerPins)
            let cornerPin = try #require(cornerPins.first?.cornerPin)
            let error = zip(cornerPin.corners, truth[index].corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
            #expect(cornerPins.count == 1)
            #expect(error <= tolerance, "frame \(index): corner \(error) px")
        }
    }

    // MARK: - Private
    // The turned movie with a box on its scrolling line as drawn on the first frame, moved by the motion data of the
    // line drawn on each frame, a sample at the centre of its box on each, and a title over it. The drawn boxes of the scrolling line come back in frame
    // order.
    private func screenDocument(in directory: TemporaryDirectory) async throws -> (JSONValue, [Rectangle]) {
        let file = directory.file("turned.mov")
        let drawn = try await TurnedMovie(scale: 0.5).write(to: file)
        let line = "[\(drawn[0].x), \(drawn[0].y), \(drawn[0].width), \(drawn[0].height)]"
        let motion = zip(times, drawn)
            .map { time, box in ClipMotionSample(time: time, position: box.center) }
            .motionData(time: 0)
        let document = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [ { "id": "footage", "kind": "media", "media": "\#(file)", "connected": [ { "kind": "rect", "stroke": { "width": 8 }, "area": \#(line), "parent": "footage", "motion": \#(motion) } ] } ],
              "clips": [ { "at": [0, 1], "kind": "title", "text": "결제 완료", "style": "title" } ] }
            """#)

        return (document, drawn)
    }

    private func planner(packs: TemporaryDirectory) -> DocumentPlanner {
        let library = ReferenceLibrary(
            packs: PackLibrary(installed: URL(fileURLWithPath: packs.path), shipped: URL(fileURLWithPath: packs.path)),
            mediaFacts: decoder
        )

        return DocumentPlanner(
            mediaFacts: decoder,
            presets: Fixture.presets,
            shaper: CoreTextShaper(),
            library: library
        )
    }

    // The box's stroke carried by its item's transform to output pixels, as the rectangle around its corners.
    private func box(in list: DisplayList) throws -> Rectangle {
        let strokes = list.items.compactMap { item -> Rectangle? in
            guard
                case let .path(path) = item.content,
                path.stroke != nil,
                case let .rect(rectangle, _) = path.geometry
            else {
                return nil
            }

            let corners = item.transform.apply(toCornersOf: rectangle)
            let xs = corners.map(\.x)
            let ys = corners.map(\.y)
            let minX = xs.min() ?? 0
            let minY = ys.min() ?? 0
            return Rectangle(x: minX, y: minY, width: (xs.max() ?? 0) - minX, height: (ys.max() ?? 0) - minY)
        }

        return try #require(strokes.first)
    }
}
