//
//  FrameExporterTests.swift
//  FramesRenderTests
//
//  Created by JSilver on 11/17/26.
//

import CoreGraphics
import Darwin
import Foundation
import FramesAVFoundation
import FramesCoreText
import FramesQuartz
import FramesTestMedia
import Testing
import os

@testable import Frames

// Stills, sheets and extracted frames written by `FrameExporter` on the real decoder, renderer, encoder and shaper,
// read back through the decoder. Serialized, so that the tests running at once read far fewer files with AVFoundation
// than the 64 at once at which its reads stop finishing (FRAMES-21 Notes).
@Suite("FrameExporter Tests", .serialized, .ownThread)
struct FrameExporterTests {
    // MARK: - Property
    // H.264 subsamples and compresses colour, so a flat colour comes back to within a few steps.
    private let tolerance = 16.0 / 255
    private let colors: [[Double]] = [[255, 0, 0], [0, 255, 0], [0, 0, 255], [128, 128, 128]]
    private let orange: [Double] = [255, 128, 0]
    private let blue: [Double] = [0, 0, 255]
    private let sheetBackground: [Double] = [32, 32, 32]

    // MARK: - Initializer

    // MARK: - Test
    @Test("still draws the sequence frames at full size side by side, each under its time label")
    func drawsStill() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        let face = try labelFace()
        let sut = exporter()

        // When
        try sut.still(document, at: [0.2, 0.7], labelFace: face, to: output.file("still.png"))

        // Then
        // The label size is 14 on a 160 wide frame, so labelled frames lie 14 apart with 14 around them, and each
        // frame starts 31 under its label's top, the first pixel edge 7 or more under the label.
        let still = try picture(at: output.file("still.png"))
        #expect(still.width == 14 + 160 + 14 + 160 + 14)
        #expect(still.height == 14 + 31 + 90 + 14)
        #expect(still.isPixel(x: 5, y: 5, sheetBackground, tolerance: 1.0 / 255))
        #expect(still.isPixel(x: 94, y: 90, orange, tolerance: 1.0 / 255))
        #expect(still.isPixel(x: 268, y: 90, blue, tolerance: 1.0 / 255))
        #expect(still.isPixel(x: 14, y: 45, orange, tolerance: 1.0 / 255))
        #expect(still.isPixel(x: 188, y: 45, blue, tolerance: 1.0 / 255))
        #expect(still.isPixel(x: 14, y: 44, sheetBackground, tolerance: 1.0 / 255))
        #expect(pixels(in: still, x: 14..<73, y: 14..<38, labelled(sheetBackground), tolerance: 2.0 / 255) > 0)
        #expect(pixels(in: still, x: 14..<73, y: 14..<38, [255, 255, 255], tolerance: 2.0 / 255) > 0)
        #expect(pixels(in: still, x: 188..<247, y: 14..<38, labelled(sheetBackground), tolerance: 2.0 / 255) > 0)
        #expect(pixels(in: still, x: 188..<247, y: 14..<38, [255, 255, 255], tolerance: 2.0 / 255) > 0)
        #expect(try contents(of: output) == ["still.png"])
    }

    @Test("a document's theme does not change how still labels its frames")
    func labelsWithoutTheme() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let plain = try sequence(in: media)
        let themed = try sequence(
            in: media,
            theme: #"""
                { "font": ["Helvetica"], "colors": { "accent": "#00FF00", "background": "#0000FF", "text": "#FF00FF" } }
                """#
        )
        let face = try labelFace()
        let sut = exporter()

        // When
        try sut.still(plain, at: [0.2], labelFace: face, to: output.file("plain.png"))
        try sut.still(themed, at: [0.2], labelFace: face, to: output.file("themed.png"))

        // Then
        #expect(try picture(at: output.file("plain.png")) == picture(at: output.file("themed.png")))
    }

    @Test("sheet lays a video's frames out on a grid, each cell at most 480 pixels on its longer side")
    func drawsVideoSheet() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let video = try await self.video(in: media)
        let face = try labelFace()
        let sut = exporter()

        // When
        try sut.sheet(
            .medium(path: video, page: nil),
            range: FrameRange(),
            columns: 2,
            labelFace: face,
            to: output.file("sheet.png")
        )

        // Then
        // 640 x 360 cells shrink to 480 x 270, where the label size is 14 and a frame starts 31 under its label's top.
        let sheet = try picture(at: output.file("sheet.png"))
        let centres = [(254, 180), (748, 180), (254, 495), (748, 495)]
        #expect(sheet.width == 14 + 480 + 14 + 480 + 14)
        #expect(sheet.height == 14 + 31 + 270 + 14 + 31 + 270 + 14)
        for (index, centre) in centres.enumerated() {
            #expect(
                sheet.isPixel(x: centre.0, y: centre.1, colors[index], tolerance: tolerance),
                "cell \(index): \(sheet.pixel(x: centre.0, y: centre.1))"
            )
        }
        #expect(pixels(in: sheet, x: 14..<73, y: 14..<38, labelled(sheetBackground), tolerance: tolerance) > 0)
        #expect(pixels(in: sheet, x: 508..<567, y: 329..<353, labelled(sheetBackground), tolerance: tolerance) > 0)
    }

    @Test("a sheet cell of an HDR video is its analysis picture, tone mapped as extract writes the frame")
    func drawsHighDynamicRangeVideoSheet() async throws {
        // Given
        // 300 cd/m² is above reference white, so it is white clipped and a light grey tone mapped.
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let video = media.file("pq.mov")
        let encoded = PerceptualQuantizer().encoded(displayLight: 300)
        try await ColorMovieWriter(size: Size(width: 160, height: 90), colorSpace: .rec2100PQ)
            .write(to: video, red: encoded, green: encoded, blue: encoded)
        let face = try labelFace()
        let sut = exporter()

        // When
        try sut.sheet(
            .medium(path: video, page: nil),
            range: FrameRange(),
            columns: 1,
            labelFace: face,
            to: output.file("sheet.png")
        )
        let files = try sut.extract(.medium(path: video, page: nil), range: .whole, to: output.file("frames"))
            .frames.map(\.file)

        // Then
        let sheet = try picture(at: output.file("sheet.png"))
        let frame = try picture(at: try #require(files.first))
        let cell = sheet.pixel(x: 94, y: 59)
        let extracted = frame.pixel(x: 80, y: 45)
        #expect(extracted[0] < 0.99, "\(extracted)")
        #expect(zip(cell, extracted).allSatisfy { abs($0 - $1) <= 2.0 / 255 }, "\(cell) \(extracted)")
    }

    @Test("a sheet of a document draws its frames as still does, and never enlarges a small frame")
    func drawsDocumentSheet() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        let face = try labelFace()
        let sut = exporter()

        // When
        try sut.sheet(
            .document(document),
            range: FrameRange(step: 0.5),
            columns: 6,
            labelFace: face,
            to: output.file("sheet.png")
        )

        // Then
        let sheet = try picture(at: output.file("sheet.png"))
        #expect(sheet.width == 14 + 160 + 14 + 160 + 14)
        #expect(sheet.isPixel(x: 94, y: 59, orange, tolerance: 1.0 / 255))
        #expect(sheet.isPixel(x: 268, y: 59, blue, tolerance: 1.0 / 255))
    }

    @Test("a sheet cell of a frame with motion blur is the frame as the renderer draws it, the mean of its samples")
    func drawsMotionBlurSheet() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let file = try image(in: media, named: "orange.png", color: orange)
        let document = try DocumentResolver().resolve(#"""
            { "kind": "sequence", "format": { "fps": 10 },
              "storyline": [ { "kind": "media", "media": "\#(file)", "duration": 1, "motionBlur": true,
                               "keyframes": [ { "at": 0, "opacity": 1, "ease": "linear" }, { "at": 1, "opacity": 0 } ] } ] }
            """#)
        let face = try labelFace()
        let sut = exporter()

        // When
        try sut.sheet(
            .document(document),
            range: FrameRange(step: 0.5),
            columns: 6,
            labelFace: face,
            to: output.file("sheet.png")
        )

        // Then
        // The exposures run over [0, 0.05) and [0.5, 0.55), so the mean opacities are those at 0.025 and 0.525.
        let sheet = try picture(at: output.file("sheet.png"))
        #expect(sheet.isPixel(x: 94, y: 59, orange.map { $0 * 0.975 }, tolerance: 2.0 / 255))
        #expect(sheet.isPixel(x: 268, y: 59, orange.map { $0 * 0.475 }, tolerance: 2.0 / 255))
    }

    @Test("extract writes a video's frames over the range at full size, named by index, into a directory it makes")
    func extractsVideo() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let video = try await self.video(in: media)
        let directory = output.file("nested/frames")
        let sut = exporter()

        // When
        let report = try sut.extract(.medium(path: video, page: nil), range: ExtractRange(from: 1, to: nil, step: nil), to: directory)
        let files = report.frames.map(\.file)

        // Then
        #expect(files == ["0000.png", "0001.png", "0002.png"].map { "\(directory)/\($0)" })
        let names = try FileManager.default.contentsOfDirectory(atPath: directory).sorted()
        #expect(names == ["0000.png", "0001.png", "0002.png"])
        for (index, file) in files.enumerated() {
            let frame = try picture(at: file)
            #expect(frame.width == 640 && frame.height == 360)
            #expect(frame.isPixel(x: 320, y: 180, colors[index + 1], tolerance: tolerance), "\(file)")
        }
    }

    @Test("extract writes a document's frames at sequence times before the range's end, without labels")
    func extractsDocument() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        let sut = exporter()

        // When
        let range = ExtractRange(from: 0.2, to: 0.8, step: .seconds(0.2))
        let report = try sut.extract(.document(document), range: range, to: output.path)
        let files = report.frames.map(\.file)

        // Then
        #expect(files.map { ($0 as NSString).lastPathComponent } == ["0000.png", "0001.png", "0002.png"])
        let frames = try files.map(picture(at:))
        #expect(frames.allSatisfy { $0.width == 160 && $0.height == 90 })
        #expect(frames.map { $0.isPixel(x: 80, y: 89, orange, tolerance: 1.0 / 255) } == [true, true, false])
        #expect(frames[2].isPixel(x: 80, y: 89, blue, tolerance: 1.0 / 255))
        #expect(report.frames.map(\.time) == [0.2, 0.4, 0.6] && report.scale == 1)
    }

    @Test("a time outside the sequence, an output that is not a PNG, a sheet of a file that is not a video, a PDF included, and a missing file stop")
    func refusesBadArguments() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        let still = media.file("orange.png")
        let page = media.file("card.pdf")
        try PageWriter().write(width: 100, height: 100, content: "1 g 0 0 100 100 re f", to: page)
        let face = try labelFace()
        let sut = exporter()

        // When, Then
        #expect(throws: AnalysisError.timeOutside(option: "--at", time: 1, end: 1, kind: "sequence")) {
            try sut.still(document, at: [0.5, 1], labelFace: face, to: output.file("still.png"))
        }
        #expect(throws: ExportError.outputExtension(path: output.file("sheet.jpg"))) {
            try sut.sheet(
                .document(document),
                range: FrameRange(),
                columns: 6,
                labelFace: face,
                to: output.file("sheet.jpg")
            )
        }
        #expect(throws: ExportError.nonPositiveColumns(0)) {
            try sut.sheet(
                .document(document),
                range: FrameRange(),
                columns: 0,
                labelFace: face,
                to: output.file("sheet.png")
            )
        }
        #expect(throws: ExportError.notVideo(path: still, kind: .image)) {
            try sut.sheet(.medium(path: still, page: nil), range: FrameRange(), columns: 6, labelFace: face, to: output.file("sheet.png"))
        }
        #expect(throws: ExportError.notVideo(path: page, kind: .page)) {
            try sut.sheet(.medium(path: page, page: nil), range: FrameRange(), columns: 6, labelFace: face, to: output.file("sheet.png"))
        }
        #expect(throws: ExportError.missingMedia(path: media.file("none.mov"))) {
            try sut.extract(.medium(path: media.file("none.mov"), page: nil), range: .whole, to: output.file("frames"))
        }
        #expect(try contents(of: output).isEmpty)
    }

    @Test("a document whose pinned file changed is refused before the directory is made")
    func refusesChangedFile() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        _ = try image(in: media, named: "orange.png", color: [255, 129, 0])
        let sut = exporter()

        // When
        let error = #expect(throws: PinnedReferenceError.self) {
            try sut.extract(.document(document), range: .whole, to: output.file("frames"))
        }

        // Then
        guard case let .changedFile(_, place) = error else {
            Issue.record("refused with \(String(describing: error))")
            return
        }
        #expect(place == "storyline[0]")
        #expect(try contents(of: output).isEmpty)
    }

    @Test("a sheet under the floor of its own list is refused before its first cell is drawn")
    func refusesSheetBeforeCells() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try motionBlurSequence(in: media)
        let face = try labelFace()
        let budget = MemoryBudget(limit: try #require(MemorySize("20MB")))
        let sut = exporter(budget: budget, failingFrame: 0)

        // When
        #expect(throws: MemoryError.self) {
            try sut.sheet(
                .document(document),
                range: FrameRange(step: 0.3),
                columns: 4,
                labelFace: face,
                to: output.file("sheet.png")
            )
        }

        // Then
        // Each frame drawn first reads its image once, 1280 x 720 at 8 bytes a pixel, and the sheet shows four such
        // frames as analysis pictures at 4 bytes a pixel; the floor is twice the larger.
        let pictures = budget.usage.holders.first { $0.holder == .pictures }
        #expect(pictures?.floor == 2 * 4 * 1280 * 720 * 4)
        // A frame drawn first, 1280 x 720 at 8 bytes a pixel, is larger than the sheet of four cells of 480 x 270, and
        // the two are never held at once.
        let frames = budget.usage.holders.first { $0.holder == .frames }
        #expect(frames?.floor == 1280 * 720 * 8)
        #expect(try contents(of: output).isEmpty)
    }

    @Test("a still under the floor of its own picture is refused before a frame is drawn")
    func refusesStillUnderFramesFloor() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try motionBlurSequence(in: media)
        let face = try labelFace()
        let budget = MemoryBudget(limit: try #require(MemorySize("20MB")))
        let sut = exporter(budget: budget, failingFrame: 0)

        // When
        #expect(throws: MemoryError.self) {
            try sut.still(document, at: [0, 0.5], labelFace: face, to: output.file("still.png"))
        }

        // Then
        // Two frames of 1280 x 720 side by side under labels of 32 pixels make a still of 2656 x 855 at 8 bytes a
        // pixel, larger than one frame drawn first; the pictures alone are within the limit.
        let frames = budget.usage.holders.first { $0.holder == .frames }
        let pictures = budget.usage.holders.first { $0.holder == .pictures }
        #expect(frames?.floor == 2656 * 855 * 8)
        #expect(pictures?.floor == 2 * 1280 * 720 * 8)
        #expect(try contents(of: output).isEmpty)
    }

    @Test("a sheet runs whole at a limit of the floor its own list and its output frames give")
    func drawsSheetAtFloor() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try motionBlurSequence(in: media)
        let face = try labelFace()
        let budget = MemoryBudget(limit: try #require(MemorySize("35.15625MB")))
        let sut = exporter(budget: budget)

        // When
        try sut.sheet(
            .document(document),
            range: FrameRange(step: 0.3),
            columns: 4,
            labelFace: face,
            to: output.file("sheet.png")
        )

        // Then
        #expect(budget.usage.floor == 2 * 4 * 1280 * 720 * 4 + 1280 * 720 * 8)
        #expect(budget.usage.peak <= budget.limit.bytes)
        #expect(try contents(of: output) == ["sheet.png"])
    }

    @Test("extract of a video under the run's floor is refused before the directory is made")
    func refusesExtractUnderFloor() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let file = try await video(in: media)
        let budget = MemoryBudget(limit: try #require(MemorySize("1MB")))
        let sut = exporter(budget: budget)

        // When
        let error = #expect(throws: MemoryError.self) {
            try sut.extract(.medium(path: file, page: nil), range: .whole, to: output.file("frames"))
        }

        // Then
        #expect(error?.description.hasPrefix("memory limit 1MB is under the ") == true)
        // The frame being written is the video's analysis picture, 640 x 360 at 4 bytes a pixel.
        let frames = budget.usage.holders.first { $0.holder == .frames }
        #expect(frames?.floor == 640 * 360 * 4)
        #expect(try contents(of: output).isEmpty)
    }

    @Test("extract of a document counts the frame being written as the renderer draws it, at 8 bytes a pixel")
    func countsExtractedDocumentFrame() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        let budget = MemoryBudget(limit: .unlimited)
        let sut = exporter(budget: budget)

        // When
        let files = try sut.extract(.document(document), range: ExtractRange(from: nil, to: nil, step: .seconds(0.5)), to: output.file("frames"))
            .frames

        // Then
        let frames = budget.usage.holders.first { $0.holder == .frames }
        #expect(files.count == 2)
        #expect(frames?.floor == 160 * 90 * 8)
    }

    @Test("extract --step frame writes every frame whose own media time lies in the range once, where a time step writes one twice and misses another")
    func extractsEveryFrame() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let video = try await self.video(in: media, frameTimes: [0, 0.1, 0.5, 0.6], end: 1)
        let sut = exporter()

        // When
        let everyFrame = try sut.extract(
            .medium(path: video, page: nil),
            range: ExtractRange(from: 0.05, to: nil, step: .frame),
            to: output.file("frames")
        )
        let stepped = try sut.extract(
            .medium(path: video, page: nil),
            range: ExtractRange(from: nil, to: nil, step: .seconds(0.2)),
            to: output.file("stepped")
        )

        // Then
        #expect(everyFrame.frames.map(\.time) == [0.1, 0.5, 0.6])
        #expect(everyFrame.scale == 1)
        for (index, frame) in everyFrame.frames.enumerated() {
            let picture = try picture(at: frame.file)
            #expect(picture.isPixel(x: 320, y: 180, colors[index + 1], tolerance: tolerance), "\(frame.file)")
        }
        #expect(stepped.frames.map(\.time) == [0, 0.1, 0.1, 0.6, 0.6])
    }

    @Test("extract --step frame of a document writes each frame k of the sequence whose time k / fps lies in the range")
    func extractsEveryDocumentFrame() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        let sut = exporter()

        // When
        let report = try sut.extract(
            .document(document),
            range: ExtractRange(from: 0.25, to: 0.55, step: .frame),
            to: output.path
        )

        // Then
        #expect(report.frames.map(\.time) == [0.3, 0.4, 0.5])
        let frames = try report.frames.map { try picture(at: $0.file) }
        #expect(frames.map { $0.isPixel(x: 80, y: 45, orange, tolerance: 1.0 / 255) } == [true, true, false])
        #expect(frames[2].isPixel(x: 80, y: 45, blue, tolerance: 1.0 / 255))
    }

    @Test("extract writes an image and a page as one frame at time 0, a page whole over white at the scale it is read at")
    func extractsStills() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let still = try image(in: media, named: "orange.png", color: orange)
        let page = media.file("card.pdf")
        try PageWriter().write(width: 100, height: 50, content: "0 0 1 rg 0 0 50 50 re f", to: page)
        let sut = exporter()

        // When
        let image = try sut.extract(.medium(path: still, page: nil), range: .whole, to: output.file("image"))
        let drawn = try sut.extract(.medium(path: page, page: 1), range: .whole, to: output.file("page"))

        // Then
        #expect(image.scale == 1 && image.frames.map(\.time) == [0])
        let imagePicture = try picture(at: try #require(image.frames.first).file)
        #expect(imagePicture.width == 160 && imagePicture.height == 90)
        #expect(drawn.scale == 4 && drawn.frames.map(\.time) == [0])
        let pagePicture = try picture(at: try #require(drawn.frames.first).file)
        #expect(pagePicture.width == 400 && pagePicture.height == 200)
        #expect(pagePicture.isPixel(x: 100, y: 100, blue, tolerance: 1.0 / 255))
        #expect(pagePicture.isPixel(x: 300, y: 100, [255, 255, 255], tolerance: 1.0 / 255))
    }

    @Test("extract of a turned video writes its picture as it is displayed, at the size probe gives")
    func extractsTurnedVideo() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let video = media.file("turned.mov")
        try await MovieWriter(
            size: Size(width: 64, height: 32),
            frameTimes: [0],
            end: 1,
            transform: CGAffineTransform(rotationAngle: .pi / 2)
        )
        .write(to: video) { canvas, _ in
            canvas.fill(red: 128, green: 128, blue: 128)
        }
        let probed = try ProbeReporter(mediaFacts: AVFoundationDecoder()).report(of: video)
        let sut = exporter()

        // When
        let report = try sut.extract(.medium(path: video, page: nil), range: .whole, to: output.path)

        // Then
        let frame = try picture(at: try #require(report.frames.first).file)
        #expect(probed.size == Size(width: 32, height: 64))
        #expect(frame.width == 32 && frame.height == 64)
        #expect(report.scale == 1)
    }

    @Test("extract reads a medium in the colour space --color-space names, over what the file says")
    func extractsInColorSpace() throws {
        // Given
        // Grey 128 read as rec709 is decoded by BT.1886's 2.4 power and encoded by sRGB's curve, about 121.
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let still = try image(in: media, named: "grey.png", color: [128, 128, 128])
        let sut = exporter()

        // When
        let tagged = try sut.extract(.medium(path: still, page: nil), range: .whole, to: output.file("tagged"))
        let corrected = try sut.extract(
            .medium(path: still, page: nil),
            range: .whole,
            colorSpace: .rec709,
            to: output.file("corrected")
        )

        // Then
        let taggedPicture = try picture(at: try #require(tagged.frames.first).file)
        let correctedPicture = try picture(at: try #require(corrected.frames.first).file)
        #expect(taggedPicture.isPixel(x: 80, y: 45, [128, 128, 128], tolerance: 1.0 / 255))
        #expect(correctedPicture.isPixel(x: 80, y: 45, [121, 121, 121], tolerance: 2.0 / 255))
    }

    @Test("a still and a page take no range, sound has no picture, a document takes no colour space and a page none of HDR")
    func refusesExtractArguments() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let still = try image(in: media, named: "orange.png", color: orange)
        let page = media.file("card.pdf")
        try PageWriter().write(width: 100, height: 50, content: "0 0 1 rg 0 0 50 50 re f", to: page)
        let tone = media.file("tone.wav")
        try await SoundWriter(end: 1).write(to: tone)
        let document = try sequence(in: media)
        let sut = exporter()

        // When, Then
        #expect(throws: ExportError.rangeOfStill(path: still, kind: .image)) {
            try sut.extract(.medium(path: still, page: nil), range: ExtractRange(from: nil, to: nil, step: .frame), to: output.file("frames"))
        }
        #expect(throws: ExportError.rangeOfStill(path: page, kind: .page)) {
            try sut.extract(.medium(path: page, page: nil), range: ExtractRange(from: 0, to: nil, step: nil), to: output.file("frames"))
        }
        #expect(throws: ExportError.noPicture(path: tone)) {
            try sut.extract(.medium(path: tone, page: nil), range: .whole, to: output.file("frames"))
        }
        #expect(throws: ExportError.colorSpaceOfDocument) {
            try sut.extract(.document(document), range: .whole, colorSpace: .srgb, to: output.file("frames"))
        }
        #expect(throws: AnalysisError.highDynamicRangePage(file: page, page: 1, colorSpace: .rec2100PQ)) {
            try sut.extract(.medium(path: page, page: nil), range: .whole, colorSpace: .rec2100PQ, to: output.file("frames"))
        }
        #expect(throws: AnalysisError.pageOfNonPDF(file: still, page: 1)) {
            try sut.extract(.medium(path: still, page: 1), range: .whole, to: output.file("frames"))
        }
        #expect(try contents(of: output).isEmpty)
    }

    @Test("extract --step frame of an image sequence writes each of its files once, at frame index / fps")
    func extractsEveryImageSequenceFrame() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let directory = try imageSequence(in: media, colors: Array(colors.prefix(3)))
        let sut = exporter()

        // When
        let report = try sut.extract(
            .imageSequence(directory: directory, fps: 4),
            range: ExtractRange(from: nil, to: nil, step: .frame),
            to: output.path
        )

        // Then
        #expect(report.frames.map(\.time) == [0, 0.25, 0.5])
        #expect(report.scale == 1)
        for (index, frame) in report.frames.enumerated() {
            let picture = try picture(at: frame.file)
            #expect(picture.isPixel(x: 80, y: 45, colors[index], tolerance: 1.0 / 255), "\(frame.file)")
        }
    }

    @Test("extract reads an image sequence in the colour space --color-space names, over what its files say")
    func extractsImageSequenceInColorSpace() throws {
        // Given
        // Grey 128 read as rec709 is decoded by BT.1886's 2.4 power and encoded by sRGB's curve, about 121.
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let directory = try imageSequence(in: media, colors: [[128, 128, 128], [128, 128, 128]])
        let sut = exporter()

        // When
        let report = try sut.extract(
            .imageSequence(directory: directory, fps: 2),
            range: ExtractRange(from: nil, to: nil, step: .frame),
            colorSpace: .rec709,
            to: output.path
        )

        // Then
        #expect(report.frames.map(\.time) == [0, 0.5])
        for frame in report.frames {
            let picture = try picture(at: frame.file)
            #expect(picture.isPixel(x: 80, y: 45, [121, 121, 121], tolerance: 2.0 / 255), "\(frame.file)")
        }
    }

    @Test("extract of a PDF of several pages without a page stops, naming its page count, before the directory is made")
    func refusesUnnamedPage() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let file = media.file("deck.pdf")
        try PageWriter().write(
            pages: [
                (width: 100, height: 50, content: "0 0 1 rg 0 0 50 50 re f"),
                (width: 100, height: 50, content: "1 0 0 rg 0 0 50 50 re f")
            ],
            to: file
        )
        let sut = exporter()

        // When
        let second = try sut.extract(.medium(path: file, page: 2), range: .whole, to: output.file("second"))

        // Then
        #expect(throws: AnalysisError.unnamedPage(file: file, pageCount: 2)) {
            try sut.extract(.medium(path: file, page: nil), range: .whole, to: output.file("frames"))
        }
        #expect(try contents(of: output) == ["second"])
        let picture = try picture(at: try #require(second.frames.first).file)
        #expect(picture.isPixel(x: 100, y: 100, [255, 0, 0], tolerance: 1.0 / 255))
    }

    @Test("extract of a video of pixel aspect 2:1 writes its picture on square pixels, at the size probe gives and scale 1")
    func extractsNonSquareVideo() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let video = media.file("anamorphic.mov")
        try await MovieWriter(size: Size(width: 64, height: 32), frameTimes: [0], end: 1, pixelAspectRatio: (2, 1))
            .write(to: video) { canvas, _ in
                canvas.fill(red: 255, green: 255, blue: 255)
                canvas.fill(Rectangle(x: 32, y: 0, width: 32, height: 32), red: 0, green: 0, blue: 255)
            }
        let probed = try ProbeReporter(mediaFacts: AVFoundationDecoder()).report(of: video)
        let sut = exporter()

        // When
        let report = try sut.extract(.medium(path: video, page: nil), range: .whole, to: output.path)

        // Then
        let frame = try picture(at: try #require(report.frames.first).file)
        #expect(probed.size == Size(width: 128, height: 32))
        #expect(frame.width == 128 && frame.height == 32)
        #expect(report.scale == 1)
        #expect(frame.isPixel(x: 32, y: 16, [255, 255, 255], tolerance: tolerance))
        #expect(frame.isPixel(x: 96, y: 16, blue, tolerance: tolerance))
    }

    @Test("extract to a stream writes a video's frames in time order as PAM images, each the bytes of its PNG, with its time and scale")
    func streamsVideo() async throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let video = try await self.video(in: media)
        let range = ExtractRange(from: nil, to: nil, step: .frame)
        let sut = exporter()

        // When
        let files = try sut.extract(.medium(path: video, page: nil), range: range, to: output.file("frames"))
        try stream(to: output.file("frames.pam")) { stream in
            try sut.extract(.medium(path: video, page: nil), range: range, to: stream)
        }

        // Then
        let images = try PAMReader.images(at: output.file("frames.pam"))
        #expect(images.count == 4)
        #expect(images.map { $0.comment("time") } == ["0", "1", "2", "3"])
        #expect(images.allSatisfy { $0.comment("scale") == "1" })
        #expect(images.allSatisfy { $0.width == 640 && $0.height == 360 && $0.depth == 4 && $0.maxValue == 255 })
        #expect(images.allSatisfy { $0.tupleType == "RGB_ALPHA" })
        for (image, frame) in zip(images, files.frames) {
            #expect(try image.pixels == PNGPixels(at: frame.file).bytes, "\(frame.file)")
        }
    }

    @Test("a document, an image, a page and an image sequence stream the pictures they write as files, with the page's scale")
    func streamsEverySource() throws {
        // Given
        let media = try TemporaryDirectory()
        let output = try TemporaryDirectory()
        let document = try sequence(in: media)
        let still = try image(in: media, named: "orange.png", color: orange)
        let page = media.file("card.pdf")
        try PageWriter().write(width: 100, height: 50, content: "0 0 1 rg 0 0 50 50 re f", to: page)
        let frames = try imageSequence(in: media, colors: colors)
        let sources: [(FrameSource, ExtractRange, times: [String], scale: String)] = [
            (.document(document), ExtractRange(from: nil, to: nil, step: .seconds(0.25)), ["0", "0.25", "0.5", "0.75"], "1"),
            (.medium(path: still, page: nil), .whole, ["0"], "1"),
            (.medium(path: page, page: 1), .whole, ["0"], "4"),
            (.imageSequence(directory: frames, fps: 10), ExtractRange(from: nil, to: nil, step: .frame), ["0", "0.1", "0.2", "0.3"], "1")
        ]
        let sut = exporter()

        for (index, (source, range, times, scale)) in sources.enumerated() {
            // When
            let files = try sut.extract(source, range: range, to: output.file("\(index)"))
            try stream(to: output.file("\(index).pam")) { stream in
                try sut.extract(source, range: range, to: stream)
            }

            // Then
            let images = try PAMReader.images(at: output.file("\(index).pam"))
            #expect(images.map { $0.comment("time") } == times)
            #expect(images.allSatisfy { $0.comment("scale") == scale })
            #expect(images.count == files.frames.count)
            for (image, frame) in zip(images, files.frames) {
                #expect(try image.pixels == PNGPixels(at: frame.file).bytes, "\(frame.file)")
            }
        }
    }

    @Test("a reader that closes the stream after its first picture ends extract without an error, drawing no frame after the next")
    func endsStreamAtClosedPipe() throws {
        // Given
        let media = try TemporaryDirectory()
        let file = try image(in: media, named: "orange.png", color: orange, size: Size(width: 1280, height: 720))
        let document = try DocumentResolver().resolve(#"""
            { "kind": "sequence", "format": { "fps": 10 }, "storyline": [ { "kind": "media", "media": "\#(file)", "duration": 1 } ] }
            """#)
        var ends: [Int32] = [0, 0]
        #expect(pipe(&ends) == 0)
        let (reading, writing) = (ends[0], ends[1])
        let first = OSAllocatedUnfairLock<PAMImage?>(initialState: nil)
        let read = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            let image = try? PAMReader(descriptor: reading).next()
            first.withLock { $0 = image }
            close(reading)
            read.signal()
        }
        // The renderer fails the third frame it is asked for: the first is written, and the second waits on the full
        // pipe, a frame of 1280 x 720 being far more than a pipe holds, until the reader closes it.
        let sut = exporter(failingFrame: 2)

        // When
        #expect(throws: Never.self) {
            try sut.extract(
                .document(document),
                range: ExtractRange(from: nil, to: nil, step: .frame),
                to: PictureStream(descriptor: writing)
            )
        }
        close(writing)
        read.wait()

        // Then
        let image = try #require(first.withLock { $0 })
        #expect(image.comment("time") == "0" && image.width == 1280 && image.height == 720)
    }

    // MARK: - Private
    // Runs `body` with a stream to a new file at `path`, closed after.
    private func stream(
        to path: String,
        _ body: (PictureStream) throws -> Void
    ) throws {
        #expect(FileManager.default.createFile(atPath: path, contents: nil))
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? handle.close() }

        try body(PictureStream(descriptor: handle.fileDescriptor))
    }

    // `failingFrame`, where given, is the frame the renderer fails to draw, counted from the first it is asked for.
    private func exporter(
        budget: MemoryBudget = MemoryBudget(limit: .unlimited),
        failingFrame: Int? = nil
    ) -> FrameExporter {
        let decoder = AVFoundationDecoder(budget: budget)
        let renderer = QuartzRenderer(decoder: decoder, budget: budget)

        return FrameExporter(
            decoder: decoder,
            renderer: failingFrame.map { FailingRenderer(renderer: renderer, failingAt: $0) } ?? renderer,
            encoder: AVFoundationEncoder(),
            mediaFacts: decoder,
            shaper: CoreTextShaper(),
            budget: budget
        )
    }

    // An orange image of 1280 x 720 fading out over one second with motion blur, at 10 frames a second.
    private func motionBlurSequence(in media: TemporaryDirectory) throws -> ResolvedSequence {
        let file = try image(in: media, named: "orange.png", color: orange, size: Size(width: 1280, height: 720))

        return try DocumentResolver().resolve(#"""
            { "kind": "sequence", "format": { "fps": 10 },
              "storyline": [ { "kind": "media", "media": "\#(file)", "duration": 1, "motionBlur": true,
                               "keyframes": [ { "at": 0, "opacity": 1, "ease": "linear" }, { "at": 1, "opacity": 0 } ] } ] }
            """#)
    }

    private func labelFace() throws -> FontFace {
        try #require(
            CoreTextShaper().face(named: "HelveticaNeue-Medium", in: "/System/Library/Fonts/HelveticaNeue.ttc")
        )
    }

    // An orange image for [0, 0.5) and a blue one for [0.5, 1), at 160 x 90 and 10 frames a second.
    private func sequence(
        in media: TemporaryDirectory,
        theme: String = "{}"
    ) throws -> ResolvedSequence {
        let first = try image(in: media, named: "orange.png", color: orange)
        let second = try image(in: media, named: "blue.png", color: blue)

        return try DocumentResolver().resolve(#"""
            { "kind": "sequence", "format": { "fps": 10 }, "theme": \#(theme),
              "storyline": [ { "kind": "media", "media": "\#(first)", "duration": 0.5 }, { "kind": "media", "media": "\#(second)", "duration": 0.5 } ] }
            """#)
    }

    // A 640 x 360 video whose frame i, shown from `frameTimes[i]` to the next, is `colors[i]`: by default from second i
    // to i + 1.
    private func video(
        in media: TemporaryDirectory,
        frameTimes: [Double] = [0, 1, 2, 3],
        end: Double = 4
    ) async throws -> String {
        let file = media.file("colors.mov")
        try await MovieWriter(size: Size(width: 640, height: 360), frameTimes: frameTimes, end: end)
            .write(to: file) { canvas, index in
                canvas.fill(red: colors[index][0], green: colors[index][1], blue: colors[index][2])
            }

        return file
    }

    private func image(
        in directory: TemporaryDirectory,
        named name: String,
        color: [Double],
        size: Size = Size(width: 160, height: 90)
    ) throws -> String {
        let file = directory.file(name)
        try ImageWriter(size: size).write(to: file) { canvas in
            canvas.fill(red: color[0], green: color[1], blue: color[2])
        }

        return file
    }

    // A directory of PNGs of 160 x 90, `0.png`, `1.png` and on, file i filled with `colors[i]`.
    private func imageSequence(
        in media: TemporaryDirectory,
        colors: [[Double]]
    ) throws -> String {
        let directory = media.file("frames")
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        for (index, color) in colors.enumerated() {
            try ImageWriter(size: Size(width: 160, height: 90)).write(to: "\(directory)/\(index).png") { canvas in
                canvas.fill(red: color[0], green: color[1], blue: color[2])
            }
        }

        return directory
    }

    private func picture(at path: String) throws -> Bitmap {
        try AVFoundationDecoder().picture(of: MediaFile.still(path), atFrame: 0).bitmap
    }

    // `color` under a label's background, black at an alpha of 0xB3.
    private func labelled(_ color: [Double]) -> [Double] {
        color.map { $0 * (1 - 0xB3 / 255.0) }
    }

    // The pixels in the area that show `color`.
    private func pixels(
        in bitmap: Bitmap,
        x columns: Range<Int>,
        y rows: Range<Int>,
        _ color: [Double],
        tolerance: Double
    ) -> Int {
        rows.flatMap { row in columns.map { column in (column, row) } }
            .filter { bitmap.isPixel(x: $0.0, y: $0.1, color, tolerance: tolerance) }
            .count
    }

    private func contents(of directory: TemporaryDirectory) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }
}
