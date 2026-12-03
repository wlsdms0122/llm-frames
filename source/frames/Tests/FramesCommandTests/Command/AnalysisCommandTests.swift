//
//  AnalysisCommandTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/17/26.
//

import Foundation
import FramesTestMedia
import Testing

@testable import Frames
@testable import FramesCommand

// `probe`, `evaluate` and `locate`, and `resolve` of motion data, run end to end on the real roles and providers.
// Serialized, so that the tests running at once read far fewer files with AVFoundation than the 64 at once at which
// its reads stop finishing (FRAMES-21 Notes).
@Suite("AnalysisCommand Tests", .serialized, .ownThread)
struct AnalysisCommandTests {
    // MARK: - Property
    private let sut: TestShell

    // MARK: - Initializer
    init() throws {
        sut = try TestShell()
    }

    // MARK: - Test
    @Test("probe prints a video's facts for people, one a line")
    func printsProbeText() async throws {
        // Given
        let video = try await movie(named: "clip.mov")

        // When
        let code = sut.run(["probe", video])

        // Then
        #expect(code == 0)
        #expect(sut.standardOutput == "kind video\nsize 64x48\nduration 1\nfps 2\nalpha no\ncolor space srgb, 8 bit\naudio none\npages none\n")
    }

    @Test("probe --json prints the probe object, its first key the command set to the version")
    func printsProbeMachineOutput() async throws {
        // Given
        let video = try await movie(named: "clip.mov")

        // When
        let code = sut.run(["probe", video, "--json"])

        // Then
        #expect(code == 0)
        #expect(try keys(of: sut.standardOutput) == ["probe", "kind", "size", "duration", "fps", "alpha", "colorSpace", "audio", "pages"])
        #expect(sut.standardOutput.hasPrefix("{\n  \"probe\": \"\(FramesVersion.current)\",\n  \"kind\": \"video\","))
    }

    @Test("probe --frames --json prints the probe object with the media time of every frame after its last key")
    func printsProbeFrames() async throws {
        // Given
        let video = try await movie(named: "clip.mov")

        // When
        let code = sut.run(["probe", video, "--frames", "--json"])

        // Then
        #expect(code == 0)
        #expect(try keys(of: sut.standardOutput) == ["probe", "kind", "size", "duration", "fps", "alpha", "colorSpace", "audio", "pages", "frames"])
        let output = try JSONReader().read(Data(sut.standardOutput.utf8)).objectValue
        #expect(output?["frames"] == .array([.number(0), .number(0.5)]))
    }

    @Test("a document whose clip writes motion data on a video resolves, its resolved clip's motion holding every sample of the data without quads")
    func resolvesMotionData() async throws {
        // Given
        let video = sut.directory.file("square.mov")
        let writer = MovieWriter(size: Size(width: 64, height: 48), frameTimes: [0, 0.1, 0.2], end: 0.3)
        try await writer.write(to: video) { canvas, _ in
            canvas.fill(red: 0, green: 0, blue: 0)
            canvas.fill(Rectangle(x: 24, y: 16, width: 16, height: 16), red: 255, green: 255, blue: 255)
        }
        let samples = [0, 0.1, 0.2].map { time in #"{ "time": \#(time), "position": [32, 24] }"# }
        let motion = #"{ "time": 0, "spans": [ [\#(samples.joined(separator: ", "))] ] }"#
        let document = try sut.write(#"""
            { "kind": "sequence", "format": { "size": [64, 48], "fps": 10 },
              "storyline": [ { "id": "square", "kind": "media", "media": "\#(video)", "connected": [
                { "kind": "rect", "stroke": { "width": 2 }, "area": [24, 16, 16, 16], "parent": "square", "motion": \#(motion) } ] } ] }
            """#, named: "moving.json")
        let resolved = sut.directory.file("moving.resolved.json")

        // When
        let code = sut.run(["resolve", document, "-o", resolved])

        // Then
        #expect(code == 0, "\(sut.standardError)")
        let text = try #require(try JSONReader().read(Data(contentsOf: URL(fileURLWithPath: resolved))).objectValue)
        let clip = try #require(text["clips"]?.arrayValue?.first?.objectValue)
        let resolvedMotion = try #require(clip["motion"]?.objectValue)
        #expect(resolvedMotion.keys == ["media", "time", "spans"])
        let spans = try #require(resolvedMotion["spans"]?.arrayValue)
        #expect(spans.count == 1)
        let firstSpan = try #require(spans.first?.arrayValue)
        let resolvedSamples = firstSpan.compactMap(\.objectValue)
        #expect(resolvedSamples.count == 3)
        #expect(resolvedSamples.allSatisfy { $0.keys == ["time", "position", "scale", "rotation"] })
    }

    @Test("evaluate always prints the evaluate object of a document at a time, from the document or its resolved one")
    func printsEvaluation() throws {
        // Given
        let document = try sut.write(sequence, named: "doc.json")
        let resolved = sut.directory.file("resolved.json")
        sut.run(["resolve", document, "-o", resolved])

        // When
        let code = sut.run(["evaluate", document, "--at", "0.25"])
        let output = sut.standardOutput
        let resolvedCode = sut.run(["evaluate", resolved, "--at", "0.25"])

        // Then
        #expect(code == 0)
        #expect(resolvedCode == 0)
        #expect(try keys(of: output) == ["evaluate", "time", "size", "items", "texts"])
        #expect(output.hasPrefix("{\n  \"evaluate\": \"\(FramesVersion.current)\",\n  \"time\": 0.25,"))
        #expect(output.contains(#""place": "storyline[0]""#))
        #expect(sut.standardOutput == output)
    }

    @Test("locate always prints the locate object of what is under a point of the output")
    func printsLocation() throws {
        // Given
        let document = try sut.write(sequence, named: "doc.json")

        // When
        let code = sut.run(["locate", document, "--at", "0.75", "--point", "80,45"])

        // Then
        #expect(code == 0)
        #expect(try keys(of: sut.standardOutput) == ["locate", "hits"])
        #expect(sut.standardOutput.contains(#""place": "storyline[1]""#))
    }

    @Test("evaluate and locate stop on --at outside the sequence, as still does", arguments: [
        ("evaluate", "1", [String]()),
        ("locate", "-0.5", ["--point", "80,45"])
    ])
    func stopsOnTimeOutsideSequence(
        command: String,
        time: String,
        options: [String]
    ) throws {
        // Given
        let document = try sut.write(sequence, named: "doc.json")

        // When
        let code = sut.run([command, document, "--at", time] + options)

        // Then
        #expect(code == 1)
        #expect(sut.standardError == """
            frames: --at \(time): the sequence has no frame then, since it runs over [0, 1)

            """)
    }

    @Test("a composition one of whose characters falls back to another face resolves, writes, reads and evaluates as one square")
    func evaluatesCompositionInTwoFaces() throws {
        // Given
        // Hiragino Sans has no Thai digit, so the composition's `๒` is set in a fallback face.
        let document = try sut.write(#"""
            { "kind": "sequence", "format": { "size": [1920, 1080], "fps": 10 },
              "theme": { "font": ["Hiragino Sans"],
                         "styles": { "body": { "size": 100, "writingMode": "vertical-rl", "align": "left" },
                                     "date": { "size": 100, "textCombineUpright": "all" } } },
              "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ],
              "clips": [ { "kind": "title", "text": [ { "text": "第" }, { "text": "1\#u{E52}", "style": "date" }, { "text": "回" } ],
                           "style": "body", "anchor": "top-left", "position": [0, 0], "at": [0, 1] } ] }
            """#, named: "composition.json")
        let resolved = sut.directory.file("resolved.json")
        let rewritten = sut.directory.file("rewritten.json")

        // When
        let resolveCode = sut.run(["resolve", document, "-o", resolved])
        let rewriteCode = sut.run(["resolve", resolved, "-o", rewritten])
        let evaluateCode = sut.run(["evaluate", resolved, "--at", "0.5"])

        // Then
        let evaluation = try #require(try JSONReader().read(Data(sut.standardOutput.utf8)).objectValue)
        let items = try #require(evaluation["items"]?.arrayValue).compactMap(\.objectValue)
        let title = try #require(items.first { $0["kind"]?.stringValue == "title" })
        let characters = try #require(title["characters"]?.arrayValue).compactMap(\.objectValue)
        let rects = characters.map { $0["rect"]?.arrayValue?.compactMap(\.numberValue) ?? [] }
        let text = try #require(try JSONReader().read(Data(contentsOf: URL(fileURLWithPath: resolved))).objectValue)
        let clip = try #require(text["clips"]?.arrayValue?.first?.objectValue)
        let runs = try #require(clip["title"]?.objectValue?["runs"]?.arrayValue).compactMap(\.objectValue)
        let faces = runs.filter { $0["source"]?.numberValue == 1 }.compactMap { $0["face"]?.stringValue }
        #expect([resolveCode, rewriteCode, evaluateCode] == [0, 0, 0])
        #expect(try Data(contentsOf: URL(fileURLWithPath: rewritten)) == Data(contentsOf: URL(fileURLWithPath: resolved)))
        #expect(faces.count == 2 && faces[0].hasPrefix("HiraginoSans-") && faces[1] != faces[0])
        #expect(characters.compactMap { $0["text"]?.stringValue } == ["第", "1", "\u{E52}", "回"])
        #expect(rects[1] == rects[2])
        #expect(rects[1].count == 4 && rects[1][1] == 100 && rects[1][3] == 100)
    }

    // MARK: - Private
    private var sequence: String {
        #"""
        { "kind": "sequence", "format": { "size": [160, 90], "fps": 10 },
          "storyline": [ { "kind": "solid", "color": "#FF8000", "duration": 0.5 }, { "kind": "solid", "color": "#0000FF", "duration": 0.5 } ] }
        """#
    }

    // One second at 2 frames a second, grey.
    private func movie(named name: String) async throws -> String {
        let file = sut.directory.file(name)
        let writer = MovieWriter(size: Size(width: 64, height: 48), frameTimes: [0, 0.5], end: 1)
        try await writer.write(to: file) { canvas, _ in
            canvas.fill(red: 128, green: 128, blue: 128)
        }

        return file
    }

    // The keys of the printed object, in the order it holds them.
    private func keys(of output: String) throws -> [String] {
        let object = try #require(try JSONReader().read(Data(output.utf8)).objectValue)

        return object.keys
    }
}
