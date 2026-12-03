//
//  FrameCommandTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/17/26.
//

import Darwin
import Foundation
import FramesTestMedia
import Testing

@testable import Frames
@testable import FramesCommand

// `still`, `sheet` and `extract` run end to end on the real roles. Serialized, so that the tests running at once read
// far fewer files with AVFoundation than the 64 at once at which its reads stop finishing (FRAMES-21 Notes).
@Suite("FrameCommand Tests", .serialized, .ownThread)
struct FrameCommandTests {
    // MARK: - Property
    private let sut: TestShell

    // MARK: - Initializer
    init() throws {
        sut = try TestShell()
    }

    // MARK: - Test
    @Test("still draws a document's frames at the times --at gives to one PNG, from the document or its resolved one")
    func drawsStill() throws {
        // Given
        let document = try sut.write(sequence, named: "doc.json")
        let resolved = sut.directory.file("resolved.json")
        let output = sut.directory.file("still.png")
        let again = sut.directory.file("again.png")
        sut.run(["resolve", document, "-o", resolved])

        // When
        let code = sut.run(["still", document, "--at", "0.2,0.7", "-o", output])
        let printed = sut.standardOutput
        let resolvedCode = sut.run(["still", resolved, "--at", "0.2", "-o", again])

        // Then
        #expect(code == 0)
        #expect(resolvedCode == 0)
        #expect(try printed == line(of: output))
        #expect(try sut.standardOutput == line(of: again))
    }

    @Test("sheet lays out a video's frames or a document's on one PNG and prints its line")
    func drawsSheet() async throws {
        // Given
        let video = try await movie(named: "clip.mov")
        let document = try sut.write(sequence, named: "doc.json")
        let videoSheet = sut.directory.file("video.png")
        let documentSheet = sut.directory.file("document.png")

        // When
        let videoCode = sut.run(["sheet", video, "-o", videoSheet, "--step", "0.5", "--cols", "2"])
        let videoOutput = sut.standardOutput
        let documentCode = sut.run(["sheet", document, "-o", documentSheet, "--from", "0.5"])

        // Then
        #expect(videoCode == 0)
        #expect(documentCode == 0)
        #expect(try videoOutput == line(of: videoSheet))
        #expect(try sut.standardOutput == line(of: documentSheet))
    }

    @Test("sheet with --memory under the run's floor stops before a cell is read, naming the floor and its holders")
    func refusesSheetUnderFloor() async throws {
        // Given
        let video = try await movie(named: "clip.mov", size: Size(width: 1280, height: 720))
        let output = sut.directory.file("sheet.png")

        // When
        let code = sut.run(["--memory", "1MB", "sheet", video, "-o", output, "--step", "0.01"])

        // Then
        #expect(code == 1)
        #expect(sut.standardError.hasPrefix("frames: memory limit 1MB is under the "))
        #expect(sut.standardError.contains(", pictures "))
        #expect(!FileManager.default.fileExists(atPath: output))
    }

    @Test("extract writes a video's frames as numbered PNGs in a directory it makes, one line for each")
    func extractsFrames() async throws {
        // Given
        let video = try await movie(named: "clip.mov")
        let directory = sut.directory.file("frames")

        // When
        let code = sut.run(["extract", video, directory, "--step", "0.5"])

        // Then
        let files = ["0000.png", "0001.png"].map { (directory as NSString).appendingPathComponent($0) }
        #expect(code == 0)
        #expect(try sut.standardOutput == files.map(line).joined())
    }

    @Test("extract of a range past the video's end stops before the directory is made")
    func stopsExtractPastEnd() async throws {
        // Given
        let video = try await movie(named: "clip.mov")
        let directory = sut.directory.file("frames")

        // When
        let code = sut.run(["extract", video, directory, "--to", "2"])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: --to 2: past the end of the video at 1\n")
        #expect(!FileManager.default.fileExists(atPath: directory))
    }

    @Test("extract --json prints the extract object, each picture with the time of its frame, and with --step frame every frame once")
    func printsExtractMachineOutput() async throws {
        // Given
        let video = try await movie(named: "clip.mov")
        let directory = sut.directory.file("frames")

        // When
        let code = sut.run(["extract", video, directory, "--step", "frame", "--json"])

        // Then
        let files = ["0000.png", "0001.png"].map { (directory as NSString).appendingPathComponent($0) }
        let output = try #require(try JSONReader().read(Data(sut.standardOutput.utf8)).objectValue)
        #expect(code == 0)
        #expect(output.keys == ["extract", "scale", "frames"])
        #expect(output["extract"] == .string(FramesVersion.current) && output["scale"] == .number(1))
        #expect(output["frames"] == .array(zip([0, 0.5], files).map { time, file in
            .object(JSONObject(members: [
                JSONMember(key: "time", value: .number(time)),
                JSONMember(key: "file", value: .string(file))
            ]))
        }))
    }

    @Test("extract - writes the frames to standard output as PAM images carrying their times and scale, and prints nothing else")
    func streamsFrames() async throws {
        // Given
        let video = try await movie(named: "clip.mov")
        let path = sut.directory.file("frames.pam")
        #expect(FileManager.default.createFile(atPath: path, contents: nil))
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        sut.streamDescriptor = handle.fileDescriptor

        // When
        let code = sut.run(["extract", video, "-", "--step", "frame"])
        try handle.close()

        // Then
        let images = try PAMReader.images(at: path)
        #expect(code == 0)
        #expect(sut.standardOutput.isEmpty && sut.standardError.isEmpty)
        #expect(images.map { $0.comment("time") } == ["0", "0.5"])
        #expect(images.allSatisfy { $0.comment("scale") == "1" && $0.width == 64 && $0.height == 48 })
    }

    @Test("a reader that closes the pipe after the first picture ends extract - with 0 and no message")
    func endsStreamAtClosedPipe() async throws {
        // Given
        let video = try await movie(named: "clip.mov", size: Size(width: 1280, height: 720))
        var ends: [Int32] = [0, 0]
        #expect(pipe(&ends) == 0)
        let (reading, writing) = (ends[0], ends[1])
        let reader = Task.detached { () -> PAMImage? in
            defer { close(reading) }

            return try? PAMReader(descriptor: reading).next()
        }
        sut.streamDescriptor = writing

        // When
        let code = sut.run(["extract", video, "-", "--step", "frame"])
        close(writing)
        let first = await reader.value

        // Then
        #expect(code == 0)
        #expect(sut.standardOutput.isEmpty && sut.standardError.isEmpty)
        #expect(first?.comment("time") == "0")
    }

    @Test("extract --page of a document and of an image sequence stops, since neither is a PDF")
    func stopsExtractPageOfNonPDF() throws {
        // Given
        let document = sut.directory.file("doc.json")
        try Data(sequence.utf8).write(to: URL(fileURLWithPath: document))
        let frames = sut.directory.file("sequence")
        try FileManager.default.createDirectory(atPath: frames, withIntermediateDirectories: false)
        let directory = sut.directory.file("frames")

        // When
        let documentCode = sut.run(["extract", document, directory, "--page", "1"])
        let documentError = sut.standardError
        let sequenceCode = sut.run(["extract", frames, directory, "--fps", "10", "--page", "2"])

        // Then
        #expect(documentCode == 1 && sequenceCode == 1)
        #expect(documentError == "frames: extract: --page names a page of a PDF, and a document is no PDF\n")
        #expect(sut.standardError == "frames: extract: --page: media \"\(frames)\" is an image sequence, not a PDF, so it has no page 2\n")
        #expect(!FileManager.default.fileExists(atPath: directory))
    }

    // MARK: - Private
    private var sequence: String {
        #"""
        { "kind": "sequence", "format": { "size": [160, 90], "fps": 10 },
          "storyline": [ { "kind": "solid", "color": "#FF8000", "duration": 0.5 }, { "kind": "solid", "color": "#0000FF", "duration": 0.5 } ] }
        """#
    }

    private func picture(named name: String) throws -> String {
        let file = sut.directory.file(name)
        try ImageWriter(size: Size(width: 32, height: 18)).write(to: file) { canvas in
            canvas.fill(red: 255, green: 128, blue: 0)
        }

        return file
    }

    // One second at 2 frames a second, grey.
    private func movie(
        named name: String,
        size: Size = Size(width: 64, height: 48)
    ) async throws -> String {
        let file = sut.directory.file(name)
        let writer = MovieWriter(size: size, frameTimes: [0, 0.5], end: 1)
        try await writer.write(to: file) { canvas, _ in
            canvas.fill(red: 128, green: 128, blue: 128)
        }

        return file
    }

    private func line(of path: String) throws -> String {
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        let bytes = (attributes[.size] as? NSNumber)?.int64Value ?? -1

        return "\(path)  \(FileSize(bytes: bytes))\n"
    }
}
