//
//  ImageSequenceCommandTests.swift
//  FramesCommandTests
//
//  Created by JSilver on 11/25/26.
//

import Foundation
import FramesTestMedia
import Testing

@testable import Frames
@testable import FramesCommand

// `probe --frames`, `extract` and `sheet` read an image sequence's directory at the rate `--fps` gives it, end to end
// on the real roles and providers. Serialized, so that the tests running at once read far fewer files with AVFoundation
// than the 64 at once at which its reads stop finishing (FRAMES-21 Notes).
@Suite("ImageSequenceCommand Tests", .serialized, .ownThread)
struct ImageSequenceCommandTests {
    // MARK: - Property
    private let sut: TestShell
    // One word on each frame, in frame order.
    private let words = ["Alpha", "Bravo", "Charlie"]

    // MARK: - Initializer
    init() throws {
        sut = try TestShell()
    }

    // MARK: - Test
    @Test("extract writes an image sequence's frames at media times, and sheet lays them out, at the rate --fps gives")
    func extractsAndSheets() throws {
        // Given
        let directory = try imageSequence()
        let output = sut.directory.file("out")
        let sheet = sut.directory.file("sheet.png")

        // When
        let extractCode = sut.run(["extract", directory, output, "--fps", "4", "--step", "0.25"])
        let extracted = sut.standardOutput
        let sheetCode = sut.run(["sheet", directory, "-o", sheet, "--fps", "2", "--step", "0.5"])

        // Then
        let files = ["0000.png", "0001.png", "0002.png"].map { (output as NSString).appendingPathComponent($0) }
        #expect(extractCode == 0, "\(sut.standardError)")
        #expect(extracted.split(separator: "\n").map { String($0.split(separator: " ").first ?? "") } == files)
        #expect(sheetCode == 0, "\(sut.standardError)")
        #expect(sut.standardOutput.hasPrefix("\(sheet)  "))
        #expect(FileManager.default.fileExists(atPath: sheet))
    }

    @Test("extract --step frame --color-space --json writes every frame of an image sequence once under its media time")
    func extractsEveryFrameInColorSpace() throws {
        // Given
        let directory = try imageSequence()
        let output = sut.directory.file("out")

        // When
        let code = sut.run([
            "extract", directory, output, "--fps", "4", "--step", "frame", "--color-space", "rec709", "--json"
        ])

        // Then
        let files = ["0000.png", "0001.png", "0002.png"].map { (output as NSString).appendingPathComponent($0) }
        let report = try #require(try JSONReader().read(Data(sut.standardOutput.utf8)).objectValue)
        let frames = report["frames"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(code == 0, "\(sut.standardError)")
        #expect(report["scale"] == .number(1))
        #expect(frames.map { $0["time"]?.numberValue } == [0, 0.25, 0.5])
        #expect(frames.map { $0["file"]?.stringValue } == files)
        #expect(files.allSatisfy { FileManager.default.fileExists(atPath: $0) })
    }

    @Test("a time past an image sequence's frame count / --fps stops as one past a video's end does")
    func stopsPastEnd() throws {
        // Given
        let directory = try imageSequence()

        // When
        let code = sut.run(["extract", directory, sut.directory.file("out"), "--fps", "2", "--to", "2"])

        // Then
        #expect(code == 1)
        #expect(sut.standardError == "frames: --to 2: past the end of the image sequence at 1.5\n")
    }

    @Test("a directory without --fps stops, naming --fps, in each command that reads it", arguments: ["probe", "extract", "sheet"])
    func stopsWithoutRate(command: String) throws {
        // Given
        let directory = try imageSequence()
        let options = switch command {
        case "extract": [sut.directory.file("out")]
        case "sheet": ["-o", sut.directory.file("sheet.png")]
        case "probe": ["--frames", "--json"]
        default: [String]()
        }

        // When
        let code = sut.run([command, directory] + options)

        // Then
        #expect(code == 1)
        #expect(sut.standardError == """
            frames: media "\(directory)" is an image sequence, whose files give no rate, so --fps gives it, as its media form's fps does

            """)
    }

    @Test("--fps on a file stops, since the file gives its own rate, and on a document, whose frames are at sequence times")
    func stopsRateOfFile() throws {
        // Given
        let image = sut.directory.file("card.png")
        try ImageWriter(size: Size(width: 32, height: 18)).write(to: image) { _ in }
        let document = try sut.write(##"{ "kind": "sequence", "storyline": [ { "kind": "solid", "color": "#000000", "duration": 1 } ] }"##, named: "doc.json")

        // When
        let fileCode = sut.run(["extract", image, sut.directory.file("out"), "--fps", "2"])
        let fileError = sut.standardError
        let documentCode = sut.run(["sheet", document, "-o", sut.directory.file("sheet.png"), "--fps", "2"])

        // Then
        #expect(fileCode == 1)
        #expect(fileError == "frames: --fps: media \"\(image)\" is no image sequence directory, and a file gives its own rate\n")
        #expect(documentCode == 1)
        #expect(sut.standardError == "frames: sheet: --fps gives an image sequence its rate, and a document's frames are at sequence times\n")
    }

    // MARK: - Private
    // A directory of one PNG for each word, numbered from 1 in natural order.
    private func imageSequence() throws -> String {
        let directory = sut.directory.file("frames")
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        for (index, word) in words.enumerated() {
            let file = (directory as NSString).appendingPathComponent("frame-\(index + 1).png")
            try ImageWriter(size: Size(width: 720, height: 400)).write(to: file) { canvas in
                canvas.fill(red: 255, green: 255, blue: 255)
                canvas.draw(word, font: "Helvetica", size: 64, x: 60, y: 200)
            }
        }

        return directory
    }
}
