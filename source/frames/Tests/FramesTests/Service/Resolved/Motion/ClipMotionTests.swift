//
//  ClipMotionTests.swift
//  FramesTests
//
//  Created by JSilver on 11/18/26.
//

import Testing

@testable import Frames

// The motion's media is a 30 fps video of 90 frames. A sample at frame n lies at media time n / 30.
@Suite("ClipMotion Tests")
struct ClipMotionTests {
    // MARK: - Property
    private let frameTimes = (0..<90).map { Double($0) / 30 }

    // MARK: - Initializer
    // MARK: - Test
    @Test("a media time one floating point step under a frame's timestamp takes that frame's motion")
    func picksFrameToTheMicrosecond() {
        // Given
        let sut = motion(spans: [(51...57).map { sample(frame: $0, position: Point(x: 200, y: 120 + Double($0 - 51) * 10)) }])

        // When
        let similarity = sut.similarity(atMediaTime: 0 + 6 * 0.3)

        // Then
        #expect(0 + 6 * 0.3 < 1.8)
        #expect(similarity == sut.similarity(atMediaTime: 1.8))
        #expect(similarity != sut.similarity(atMediaTime: 1.8 - 1.0 / 30))
    }

    @Test("a media time between two frames takes the motion of the earlier frame")
    func holdsEarlierFrame() {
        // Given
        let sut = motion(spans: [[sample(frame: 51, position: Point(x: 0, y: 0)), sample(frame: 57, position: Point(x: 0, y: 60))]])

        // When
        let similarity = sut.similarity(atMediaTime: 1.81)

        // Then
        #expect(similarity == sut.similarity(atMediaTime: 1.8))
        #expect(similarity != sut.similarity(atMediaTime: 1.8 + 1.0 / 30))
    }

    @Test("between two samples the position, the scale, the rotation and each corner of the quad are linear in media time")
    func interpolatesBetweenSamples() {
        // Given
        // Frame 54 lies a quarter of the way from the sample at frame 51 to the sample at frame 63.
        let first = ClipMotionSample(
            time: 51.0 / 30,
            position: Point(x: 100, y: 200),
            scale: 1,
            rotation: 10,
            quad: Quad(Rectangle(x: 0, y: 0, width: 100, height: 100))
        )
        let last = ClipMotionSample(
            time: 63.0 / 30,
            position: Point(x: 140, y: 160),
            scale: 3,
            rotation: 50,
            quad: Quad(
                topLeft: Point(x: 40, y: 0),
                topRight: Point(x: 180, y: 20),
                bottomRight: Point(x: 100, y: 140),
                bottomLeft: Point(x: 0, y: 100)
            )
        )
        let sut = motion(spans: [[first, last]])

        // When
        let sample = sut.sample(atMediaTime: 54.0 / 30)

        // Then
        expectClose(sample.position, Point(x: 110, y: 190))
        #expect(abs(sample.scale - 1.5) < 1e-9)
        #expect(abs(sample.rotation - 20) < 1e-9)
        expectClose(sample.quad?.topLeft, Point(x: 10, y: 0))
        expectClose(sample.quad?.topRight, Point(x: 120, y: 5))
        expectClose(sample.quad?.bottomRight, Point(x: 100, y: 110))
        expectClose(sample.quad?.bottomLeft, Point(x: 0, y: 100))
    }

    @Test("a span of two samples is a straight move at a constant speed over the frames between them")
    func movesStraightBetweenTwoSamples() {
        // Given
        let sut = motion(spans: [[sample(frame: 30, position: Point(x: 960, y: 540)), sample(frame: 60, position: Point(x: 1160, y: 540))]])

        // When
        let steps = (30..<60).map { frame in
            sut.sample(atMediaTime: Double(frame + 1) / 30).position.x - sut.sample(atMediaTime: Double(frame) / 30).position.x
        }

        // Then
        #expect(steps.allSatisfy { abs($0 - 200.0 / 30) < 1e-9 })
        #expect(sut.sample(atMediaTime: 1.5).position == Point(x: 1060, y: 540))
    }

    @Test(
        "the motion and the homography are the identity on the reference frame, a sample's or interpolated",
        arguments: [51.0 / 30, 54.0 / 30]
    )
    func isIdentityOnReferenceFrame(mediaTime: Double) throws {
        // Given
        let quad = Quad(Rectangle(x: 0, y: 0, width: 100, height: 100))
        let first = ClipMotionSample(time: 51.0 / 30, position: Point(x: 100, y: 200), scale: 2, rotation: 10, quad: quad)
        let last = ClipMotionSample(
            time: 63.0 / 30,
            position: Point(x: 140, y: 160),
            scale: 3,
            rotation: 50,
            quad: quad.applying(AffineTransform(translation: Point(x: 30, y: 10)))
        )
        let sut = ClipMotion(mediaTime: mediaTime, spans: [ClipMotionSpan(samples: [first, last])], frameTimes: frameTimes)

        // When
        let similarity = sut.similarity(atMediaTime: mediaTime)
        let homography = try #require(sut.homography(atMediaTime: mediaTime))

        // Then
        expectClose(similarity.carry(Point(x: 37, y: 81)), Point(x: 37, y: 81))
        expectClose(similarity.carry(Point(x: -5, y: 12)), Point(x: -5, y: 12))
        expectClose(homography.apply(to: Point(x: 37, y: 81)), Point(x: 37, y: 81))
    }

    @Test("the motion turns and scales about the reference frame's position and takes it to the position on the frame")
    func carriesAboutReferencePosition() {
        // Given
        let reference = ClipMotionSample(time: 1, position: Point(x: 50, y: 25), scale: 2, rotation: 10)
        let later = ClipMotionSample(time: 2, position: Point(x: 250, y: -15), scale: 4, rotation: 100)
        let sut = ClipMotion(
            mediaTime: 1,
            spans: [ClipMotionSpan(samples: [reference, later])],
            frameTimes: [1, 2]
        )

        // When
        let similarity = sut.similarity(atMediaTime: 2)

        // Then
        // M(x) = (4 / 2) R(90) (x - (50, 25)) + (250, -15): (60, 25) is 10 right of p₀, so it lands 20 below p.
        expectClose(similarity.carry(Point(x: 50, y: 25)), Point(x: 250, y: -15))
        expectClose(similarity.carry(Point(x: 60, y: 25)), Point(x: 250, y: 5))
    }

    @Test("without quads the homography is the motion")
    func takesMotionAsHomographyWithoutQuads() throws {
        // Given
        let reference = ClipMotionSample(time: 1, position: Point(x: 50, y: 25))
        let later = ClipMotionSample(time: 2, position: Point(x: 80, y: 45), scale: 2, rotation: 30)
        let sut = ClipMotion(mediaTime: 1, spans: [ClipMotionSpan(samples: [reference, later])], frameTimes: [1, 2])

        // When
        let homography = try #require(sut.homography(atMediaTime: 2))

        // Then
        let point = Point(x: 13, y: -7)
        expectClose(homography.apply(to: point), sut.similarity(atMediaTime: 2).carry(point))
    }

    @Test("with quads the homography takes the reference frame's quad to the frame's")
    func takesQuadToQuad() throws {
        // Given
        let quad = Quad(Rectangle(x: 0, y: 0, width: 100, height: 100))
        let far = Quad(
            topLeft: Point(x: 0, y: 0),
            topRight: Point(x: 100, y: 0),
            bottomRight: Point(x: 60, y: 50),
            bottomLeft: Point(x: 40, y: 50)
        )
        let sut = ClipMotion(
            mediaTime: 1,
            spans: [ClipMotionSpan(samples: [ClipMotionSample(time: 1, quad: quad), ClipMotionSample(time: 2, quad: far)])],
            frameTimes: [1, 2]
        )

        // When
        let homography = try #require(sut.homography(atMediaTime: 2))

        // Then
        for (corner, expected) in zip(quad.corners, far.corners) {
            expectClose(homography.apply(to: corner), expected)
        }
    }

    @Test(
        "a frame no span covers has no motion of its own, and takes the last covered frame's before it or the first's after",
        arguments: [
            (40, 51, false),
            (52, 52, true),
            (54, 53, false),
            (57, 53, false),
            (60, 60, true),
            (80, 62, false)
        ] as [(Int, Int, Bool)]
    )
    func holdsNearestCoveredFrame(
        frame: Int,
        coveredFrame: Int,
        isCovered: Bool
    ) {
        // Given
        let mediaTime = Double(frame) / 30
        let coveredTime = Double(coveredFrame) / 30
        // The spans cover frames 51 to 53 and 60 to 62, each moving 10 pixels right per frame.
        let sut = motion(spans: [
            (51...53).map { sample(frame: $0, position: Point(x: Double($0) * 10, y: 0)) },
            (60...62).map { sample(frame: $0, position: Point(x: Double($0) * 10, y: 0)) }
        ])

        // When
        let similarity = sut.similarity(atMediaTime: mediaTime)

        // Then
        #expect(sut.covers(mediaTime: mediaTime) == isCovered)
        #expect(similarity == sut.similarity(atMediaTime: coveredTime))
    }

    // MARK: - Private
    private func motion(spans: [[ClipMotionSample]]) -> ClipMotion {
        ClipMotion(mediaTime: spans[0][0].time, spans: spans.map(ClipMotionSpan.init(samples:)), frameTimes: frameTimes)
    }

    private func sample(
        frame: Int,
        position: Point
    ) -> ClipMotionSample {
        ClipMotionSample(time: frameTimes[frame], position: position)
    }

    private func expectClose(
        _ point: Point?,
        _ expected: Point,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        guard let point else {
            Issue.record("no point where \(expected) is expected", sourceLocation: sourceLocation)
            return
        }

        #expect(abs(point.x - expected.x) < 1e-9, "\(point) is not \(expected)", sourceLocation: sourceLocation)
        #expect(abs(point.y - expected.y) < 1e-9, "\(point) is not \(expected)", sourceLocation: sourceLocation)
    }
}
