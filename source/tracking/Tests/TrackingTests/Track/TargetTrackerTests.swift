//
//  TargetTrackerTests.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import Testing
@testable import Tracking

@Suite("TargetTracker Tests")
struct TargetTrackerTests {
    // MARK: - Property
    private let times = [0, 0.04, 0.08, 0.12, 0.16]
    private let medium = MediumFrames(
        frameTimes: [0, 0.04, 0.08, 0.12, 0.16],
        picture: Rectangle(x: 0, y: 0, width: 640, height: 360),
        duration: 0.2
    )

    // MARK: - Initializer
    // MARK: - Test
    @Test("a target inside the picture is given to the tracker as it is, from the frame shown at its time")
    func givesTargetInside() throws {
        // Given
        let target = Quad(Rectangle(x: 100, y: 100, width: 80, height: 60))
        let tracker = ScriptedTracker { given in times.map { TrackedFrame(time: $0, quad: given) } }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, _) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: 0.1, over: 0...0.2)

        // Then
        #expect(tracker.given.map(\.quad) == [target])
        #expect(tracker.given.map(\.start) == [2])
        #expect(frames.map(\.time) == times)
        #expect(frames.allSatisfy { $0.quad == target })
    }

    @Test("a target partly outside is tracked by the rectangle bounding its part inside, carried back by H(g → r)")
    func carriesPartInside() throws {
        // Given
        let target = Quad(Rectangle(x: -40, y: 100, width: 80, height: 60))
        let tracker = ScriptedTracker { given in
            times.indices.map { index in
                let offset = Double(index) * 10
                return TrackedFrame(time: times[index], quad: Quad(Rectangle(x: offset, y: 100, width: 40, height: 60)))
            }
        }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, _) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: 0, over: 0...0.2)

        // Then
        #expect(tracker.given.map(\.quad) == [Quad(Rectangle(x: 0, y: 100, width: 40, height: 60))])
        #expect(frames.count == times.count)
        for (index, frame) in frames.enumerated() {
            let expected = Quad(Rectangle(x: -40 + Double(index) * 10, y: 100, width: 80, height: 60))
            #expect(zip(frame.quad.corners, expected.corners).allSatisfy { abs($0.x - $1.x) < 1e-9 && abs($0.y - $1.y) < 1e-9 })
        }
    }

    @Test("a target with no part inside the picture is tracked on no frame, and the tracker is not run")
    func tracksNothingOutside() throws {
        // Given
        let target = Quad(Rectangle(x: 700, y: 100, width: 80, height: 60))
        let tracker = ScriptedTracker { given in [TrackedFrame(time: 0, quad: given)] }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, _) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: 0, over: 0...0.2)

        // Then
        #expect(frames.isEmpty)
        #expect(tracker.given.isEmpty)
    }

    @Test(
        "a frame whose quad is not strictly convex or runs the other way round ends the track before it in that direction",
        arguments: [0, 4]
    )
    func endsBeforeFoldedFrame(folded: Int) throws {
        // Given
        let target = Quad(Rectangle(x: 100, y: 100, width: 80, height: 60))
        let mirrored = Quad(topLeft: target.topRight, topRight: target.topLeft, bottomRight: target.bottomLeft, bottomLeft: target.bottomRight)
        let flat = Quad(topLeft: target.topLeft, topRight: target.topRight, bottomRight: target.topRight, bottomLeft: target.topLeft)
        let tracker = ScriptedTracker { given in
            times.indices.map { index in
                let quad = index == folded ? (folded == 0 ? flat : mirrored) : given
                return TrackedFrame(time: times[index], quad: quad)
            }
        }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, _) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: 0.08, over: 0...0.2)

        // Then
        #expect(frames.map(\.time) == times.indices.filter { $0 != folded }.map { times[$0] })
    }

    @Test("a target whose frame at its time is not tracked is tracked on no frame")
    func tracksNothingWhenOwnFrameFolds() throws {
        // Given
        let target = Quad(Rectangle(x: 100, y: 100, width: 80, height: 60))
        let mirrored = Quad(topLeft: target.topRight, topRight: target.topLeft, bottomRight: target.bottomLeft, bottomLeft: target.bottomRight)
        let tracker = ScriptedTracker { given in times.map { TrackedFrame(time: $0, quad: $0 == 0.08 ? mirrored : given) } }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, _) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: 0.09, over: 0...0.2)

        // Then
        #expect(frames.isEmpty)
    }

    @Test(
        "each frame keeps the confidence the tracker reports, for a target inside and one carried back from its part inside",
        arguments: [100.0, -40]
    )
    func keepsConfidence(left: Double) throws {
        // Given
        let target = Quad(Rectangle(x: left, y: 100, width: 80, height: 60))
        let confidences = [1, 0.4, 0.5, 1, 0.9]
        let tracker = ScriptedTracker { given in
            times.indices.map { index in TrackedFrame(time: times[index], quad: given, confidence: confidences[index]) }
        }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, _) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: 0, over: 0...0.2)

        // Then
        #expect(frames.map(\.time) == times)
        #expect(frames.map(\.confidence) == confidences)
    }

    @Test("tracking that stops below a confidence ends each direction before the first frame below it")
    func stopsBelowConfidence() throws {
        // Given
        let target = Quad(Rectangle(x: 100, y: 100, width: 80, height: 60))
        let confidences = [0.5, 1, 0.8, 0.4, 1]
        let tracker = ScriptedTracker { given in
            times.indices.map { index in TrackedFrame(time: times[index], quad: given, confidence: confidences[index]) }
        }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, ends) = try sut.track(
            target,
            in: medium,
            pictures: pictures,
            atMediaTime: times[1],
            over: 0...0.2,
            stoppingBelow: 0.6
        )

        // Then
        #expect(frames.map(\.time) == [times[1], times[2]])
        #expect(
            ends == [
                TrackEnd(time: times[0], reason: .belowConfidence),
                TrackEnd(time: times[3], reason: .belowConfidence)
            ]
        )
    }

    @Test("a direction the tracker loses the target in ends at the first frame asked past the last it tracked")
    func endsWhereLost() throws {
        // Given
        let target = Quad(Rectangle(x: 100, y: 100, width: 80, height: 60))
        let tracker = ScriptedTracker { given in times[1...2].map { TrackedFrame(time: $0, quad: given) } }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, ends) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: times[1], over: 0...0.2)

        // Then
        #expect(frames.map(\.time) == [times[1], times[2]])
        #expect(ends == [TrackEnd(time: times[0], reason: .lost), TrackEnd(time: times[3], reason: .lost)])
    }

    @Test("a track over every frame asked has no end before them")
    func endsNowhereOverEveryFrame() throws {
        // Given
        let target = Quad(Rectangle(x: 100, y: 100, width: 80, height: 60))
        let tracker = ScriptedTracker { given in times[1...3].map { TrackedFrame(time: $0, quad: given) } }
        let sut = TargetTracker(tracker: tracker)

        // When
        let (frames, ends) = try sut.track(target, in: medium, pictures: pictures, atMediaTime: 0.04, over: 0.04...0.12)

        // Then
        #expect(frames.map(\.time) == [times[1], times[2], times[3]])
        #expect(ends.isEmpty)
    }

    // MARK: - Private
    private var pictures: PictureList {
        PictureList(frameTimes: times, pictures: [])
    }
}
