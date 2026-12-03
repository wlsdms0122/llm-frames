//
//  PlayReaderTests.swift
//  FramesAVFoundationTests
//
//  Created by JSilver on 11/26/26.
//

import CoreVideo
import Foundation
import Frames
@testable import FramesAVFoundation
import FramesTestMedia
import Testing

// A play's reader reading frames in a turn and holding them (FRAMES-21 Rules). Serialized, so that the tests running
// at once read far fewer files with AVFoundation than the 64 at once at which its reads stop finishing (FRAMES-21
// Notes).
@Suite("PlayReader Tests", .serialized, .ownThread)
struct PlayReaderTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a reader opened for a turn holds the frames it read past the one asked, and a reader opened again is counted")
    func holdsTurnFrames() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let sut = PlayReader(video: try #require(try VideoReader(path: movie)))
        sut.expect(frames: Array(3..<12))

        // When
        let first = try #require(try sut.buffer(atFrame: 2, path: movie, turn: 4, room: 0) { true })
        let held = (0..<12).filter { sut.holds(frame: $0) }
        let fromHeld = try #require(try sut.buffer(atFrame: 4, path: movie, turn: 1, room: 0) { true })
        let heldAfter = (0..<12).filter { sut.holds(frame: $0) }
        sut.close()
        let again = try #require(try sut.buffer(atFrame: 9, path: movie, turn: 1, room: 0) { true })

        // Then
        #expect(!first.reopened)
        #expect(held == [3, 4, 5])
        #expect(fromHeld.decoded == 0 && !fromHeld.reopened)
        #expect(heldAfter == [5])
        #expect(again.reopened)
        #expect(!sut.holdsFrames)
    }

    @Test("a turn reads the frames after the one asked that the play was told it asks next, whatever the steps between them")
    func holdsTurnFramesTold() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let sut = PlayReader(video: try #require(try VideoReader(path: movie)))
        _ = try sut.buffer(atFrame: 0, path: movie, turn: 1, room: 0) { true }
        _ = try sut.buffer(atFrame: 2, path: movie, turn: 1, room: 0) { true }
        sut.close()
        sut.expect(frames: [4, 5, 8, 9, 11])

        // When
        let turn = try #require(try sut.buffer(atFrame: 4, path: movie, turn: 4, room: 0) { true })
        let held = (0..<12).filter { sut.holds(frame: $0) }

        // Then
        #expect(turn.reopened)
        #expect(held == [5, 8, 9])
    }

    @Test("a turn holds no frame of a play told none after the one asked, and a telling takes the place of the one before")
    func holdsOnlyFramesToldLast() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let sut = PlayReader(video: try #require(try VideoReader(path: movie)))
        let untold = PlayReader(video: try #require(try VideoReader(path: movie)))
        sut.expect(frames: [3, 4, 5])
        sut.expect(frames: [2, 1, 0, 12])

        // When
        _ = try sut.buffer(atFrame: 2, path: movie, turn: 4, room: 0) { true }
        _ = try untold.buffer(atFrame: 2, path: movie, turn: 4, room: 0) { true }

        // Then
        #expect(!sut.holdsFrames)
        #expect(sut.turnHolds(atFrame: 2, turn: 4) == 0)
        #expect(!untold.holdsFrames)
    }

    @Test("a frame that needs a reader opened opens none where the reader is not admitted, and a held frame needs none")
    func opensOnlyAdmittedReader() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let sut = PlayReader(video: try #require(try VideoReader(path: movie)))
        sut.expect(frames: [1, 2])
        _ = try sut.buffer(atFrame: 0, path: movie, turn: 3, room: 0) { true }
        sut.close()

        // When
        let fromHeld = try sut.buffer(atFrame: 1, path: movie, turn: 1, room: 0) { false }
        let refused = try sut.buffer(atFrame: 6, path: movie, turn: 1, room: 0) { false }
        let heldAfterRefusal = (0..<12).filter { sut.holds(frame: $0) }
        let admitted = try sut.buffer(atFrame: 6, path: movie, turn: 1, room: 0) { true }

        // Then
        #expect(fromHeld?.decoded == 0)
        #expect(refused == nil)
        #expect(heldAfterRefusal == [2])
        #expect(admitted?.reopened == true)
    }

    @Test("a turn holds as many of its frames as the budget grants its turns, gives them back as they are let go of, and a frame it does not hold is read from the reader")
    func holdsTurnFramesWithinBudget() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let probe = PlayReader(video: try #require(try VideoReader(path: movie)))
        let probed = try #require(try probe.buffer(atFrame: 0, path: movie, turn: 1, room: 0) { true })
        let bytes = CVPixelBufferGetDataSize(probed.buffer)
        let budget = MemoryBudget(limit: .unlimited)
        let limited = MemoryBudget(limit: try #require(MemorySize("1MB")))
        limited.require(MemorySize.megabyte - 2 * bytes, for: .frames)
        let sut = PlayReader(video: try #require(try VideoReader(path: movie)), budget: limited)
        let free = PlayReader(video: try #require(try VideoReader(path: movie)), budget: budget)
        sut.expect(frames: Array(3..<12))
        free.expect(frames: Array(3..<12))

        // When
        _ = try sut.buffer(atFrame: 2, path: movie, turn: 6, room: 0) { true }
        let held = (0..<12).filter { sut.holds(frame: $0) }
        let past = try #require(try sut.buffer(atFrame: 5, path: movie, turn: 1, room: 0) { true })
        _ = try free.buffer(atFrame: 2, path: movie, turn: 6, room: 0) { true }
        _ = try free.buffer(atFrame: 9, path: movie, turn: 1, room: 0) { true }

        // Then
        #expect(held == [3, 4])
        #expect(!past.reopened)
        let turns = try #require(limited.usage.holders.first { $0.holder == .turns })
        #expect(turns.refused == 1 && turns.peak == 2 * bytes)
        let freeTurns = try #require(budget.usage.holders.first { $0.holder == .turns })
        #expect(freeTurns.peak == 5 * bytes && freeTurns.refused == 0)
    }

    @Test("a turn holds its frames first in the room its admission was granted, and gives back what they do not hold")
    func holdsTurnFramesInGrantedRoom() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let probe = PlayReader(video: try #require(try VideoReader(path: movie)))
        let probed = try #require(try probe.buffer(atFrame: 0, path: movie, turn: 1, room: 0) { true })
        let bytes = CVPixelBufferGetDataSize(probed.buffer)
        let budget = MemoryBudget(limit: try #require(MemorySize("1MB")))
        budget.require(MemorySize.megabyte - 5 * bytes, for: .frames)
        let granted = budget.take(5 * bytes, for: .turns)
        let sut = PlayReader(video: try #require(try VideoReader(path: movie)), budget: budget)
        sut.expect(frames: Array(3..<12))

        // When
        _ = try sut.buffer(atFrame: 2, path: movie, turn: 3, room: 5 * bytes) { true }
        let held = (0..<12).filter { sut.holds(frame: $0) }

        // Then
        #expect(granted)
        #expect(held == [3, 4])
        let turns = try #require(budget.usage.holders.first { $0.holder == .turns })
        #expect(turns.refused == 0)
        #expect(budget.take(3 * bytes, for: .readAhead))
        #expect(!budget.take(1, for: .readAhead))
    }

    @Test("an ended play lets go of its reader and gives back the frames its turn holds, so its next frame is decoded")
    func endsPlay() async throws {
        // Given
        let directory = try TemporaryDirectory()
        let movie = try await Self.movie(in: directory)
        let budget = MemoryBudget(limit: try #require(MemorySize("1GB")))
        let sut = PlayReader(video: try #require(try VideoReader(path: movie)), budget: budget)
        sut.expect(frames: Array(3..<12))
        _ = try sut.buffer(atFrame: 2, path: movie, turn: 4, room: 0) { true }
        let heldBefore = budget.counted

        // When
        sut.end()
        let next = try #require(try sut.buffer(atFrame: 3, path: movie, turn: 1, room: 0) { true })

        // Then
        #expect(heldBefore > 0)
        #expect(budget.counted == 0)
        #expect(!sut.holdsFrames)
        #expect(next.decoded > 0)
    }

    // MARK: - Private
    // A video of 12 frames at 30 fps, each showing its index as a code.
    private static func movie(in directory: TemporaryDirectory) async throws -> String {
        let times = (0..<12).map { Double($0) / 30 }
        let movie = directory.file("code.mp4")
        try await MovieWriter(size: Size(width: 64, height: 48), frameTimes: times, end: 12.0 / 30)
            .write(to: movie) { canvas, index in
                canvas.fill(red: 40, green: 90, blue: 200)
                canvas.drawCode(index)
            }

        return movie
    }
}
