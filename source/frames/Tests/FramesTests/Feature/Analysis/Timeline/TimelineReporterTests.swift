//
//  TimelineReporterTests.swift
//  FramesTests
//
//  Created by JSilver on 11/15/26.
//

import Testing

@testable import Frames

@Suite("TimelineReporter Tests")
struct TimelineReporterTests {
    // MARK: - Property
    private let sut = TimelineReporter(planner: Fixture.documentPlanner)
    private let document = ##"""
        { "kind": "sequence",
          "storyline": [
            { "id": "intro", "kind": "media", "media": "/abs/short.mp4", "in": 1, "out": 3,
              "connected": [ { "kind": "rect", "stroke": { "width": 8 }, "area": [400, 1200, 200, 60], "parent": "intro", "animation": "frames/pulse" } ] },
            { "kind": "solid", "color": "#000000", "duration": 2, "transition": { "preset": "frames/flash", "seconds": 1 } }
          ],
          "clips": [
            { "at": [0, 4], "kind": "title", "text": "Top", "style": "title", "lane": 2, "animation": { "preset": "frames/pop", "by": "word" } },
            { "at": 1, "kind": "audio", "media": "/abs/ding.wav" }
          ] }
        """##

    // A span covers `/abs/footage.mp4` up to media second 1.9, so a box with its motion there from clip second 1.5 is
    // visible until the frame shown then ends.
    private let writer = MotionDataWriter(
        frameTimes: ["/abs/footage.mp4": Fixture.footageFrameTimes],
        covered: ["/abs/footage.mp4": 0...1.9]
    )

    // `/abs/page.png` is 1000 by 800, fit into a 1000 by 1000 frame, so its media pixels are output pixels moved down by
    // 100 and its conformed crop covers the frame: a null on it by area, a rect turned a quarter about its centre, a media clip at half size with a mask, a rect
    // with a corner pin and an audio clip.
    private let placed = ##"""
        { "kind": "sequence", "format": { "size": [1000, 1000] },
          "storyline": [
            { "id": "page", "kind": "media", "media": "/abs/page.png", "duration": 2,
              "connected": [ { "id": "anchor", "at": [0, 2], "kind": "null", "parent": "page", "area": [100, 100, 200, 100] } ] } ],
          "clips": [
            { "id": "spun", "at": [0, 2], "kind": "rect", "fill": "#FFFFFF", "width": 100, "height": 50, "position": [500, 500], "rotation": 90 },
            { "id": "masked", "at": [0, 2], "kind": "media", "media": "/abs/page.png", "width": 500, "position": [250, 250],
              "mask": { "kind": "rect", "area": [0, 0, 500, 400] } },
            { "id": "pinned", "at": [0, 2], "kind": "rect", "fill": "#FFFFFF", "width": 100, "height": 100,
              "cornerPin": [[10, 10], [110, 20], [100, 120], [20, 110]] },
            { "at": 0, "kind": "audio", "media": "/abs/ding.wav" } ] }
        """##

    // A compound clip at half size in the top left, whose nested storyline clip of `/abs/light-leak.mov`, 1920 by 1080,
    // fills its frame from media second 1 and holds a rect parented to it.
    private let nested = ##"""
        { "kind": "sequence", "format": { "size": [1000, 1000] },
          "storyline": [ { "kind": "media", "media": "/abs/page.png", "duration": 2 } ],
          "clips": [
            { "id": "inner", "at": [0, 2], "kind": "media", "width": 960, "position": [480, 270],
              "media": { "kind": "sequence", "format": { "size": [1920, 1080] },
                "storyline": [ { "id": "innerShot", "kind": "media", "media": "/abs/light-leak.mov", "in": 1, "out": 3,
                  "connected": [ { "id": "innerBox", "at": [0, 2], "kind": "rect", "fill": "#FFFFFF", "parent": "innerShot",
                                   "width": 100, "height": 50, "position": [60, 45] } ] } ] } } ] }
        """##

    // MARK: - Initializer
    // MARK: - Test
    @Test("the machine output is the timeline object FRAMES-23 gives, with places, ranges, transitions, parents and units")
    func writesMachineOutput() throws {
        // Given
        let value = try Fixture.json(document)

        // When
        let report = try sut.report(of: value)

        // Then
        let expected = #"""
            {"timeline": "\#(FramesVersion.current)", "duration": 4, "storyline": [\#
            {"place": "storyline[0]#intro", "id": "intro", "kind": "video", "media": "/abs/short.mp4", "page": null, "edit": [0, 2], "drawn": [0, 2.5], "clip": [1, 3], "source": [1, 3], "sound": null, "speed": 1, "timeRemap": false, "transition": null, "fps": null, "instant": 0, "clock": {"clip": "storyline[0]#intro", "origin": -1, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "media", "clip": "storyline[0]#intro"}, "motion": {"clip": "storyline[0]#intro", "first": 1, "last": 3}}, \#
            {"place": "storyline[1]", "id": null, "kind": "solid", "media": null, "page": null, "edit": [2, 4], "drawn": [1.5, 4], "clip": [0, 2], "source": null, "sound": null, "speed": 1, "timeRemap": false, "transition": {"preset": "frames/flash", "seconds": 1}, "fps": null, "instant": 2, "clock": {"clip": "storyline[1]", "origin": 2, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "output", "clip": null}, "motion": null}], \#
            "clips": [\#
            {"place": "storyline[0]#intro.connected[0]", "id": null, "kind": "rect", "media": null, "page": null, "visible": [0, 2], "uncovered": [], "held": [], "source": null, "sound": null, "lane": 1, "storyline": "storyline[0]#intro", "parent": "storyline[0]#intro", "animation": {"entrance": {"preset": "frames/pulse", "seconds": 0.25}, "loop": {"preset": "frames/pulse", "period": 1}, "exit": {"preset": "frames/pulse", "seconds": 0.25}, "by": null, "stagger": null, "order": null}, "fps": null, "instant": 0, "clock": {"clip": "storyline[0]#intro", "origin": -1, "speed": 1}, "space": {"kind": "media", "clip": "storyline[0]#intro"}, "ownSpace": {"kind": "media", "clip": "storyline[0]#intro"}, "motion": {"clip": "storyline[0]#intro", "first": 1, "last": 3}}, \#
            {"place": "clips[0]", "id": null, "kind": "title", "media": null, "page": null, "visible": [0, 4], "uncovered": [], "held": [], "source": null, "sound": null, "lane": 2, "storyline": null, "parent": null, "animation": {"entrance": {"preset": "frames/pop", "seconds": 0.25}, "loop": null, "exit": null, "by": "word", "stagger": 0.12, "order": "forward"}, "fps": null, "instant": 0, "clock": {"clip": null, "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "text", "clip": "clips[0]"}, "motion": null}, \#
            {"place": "clips[1]", "id": null, "kind": "audio", "media": "/abs/ding.wav", "page": null, "visible": [1, 2.5], "uncovered": [], "held": [], "source": [0, null], "sound": null, "lane": null, "storyline": null, "parent": null, "animation": null, "fps": null, "instant": 1, "clock": {"clip": null, "origin": 0, "speed": 1}, "space": null, "ownSpace": null, "motion": null}]}
            """#
        #expect(report.machineOutput.written == expected)
    }

    @Test("a resolved document reports the ranges it holds, with no preset names, its media pinned and no audio clips")
    func reportsResolvedDocument() throws {
        // Given
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(Fixture.json(document)), hashes: FileHashTable())

        // When
        let report = sut.report(of: resolved)

        // Then
        let expected = #"""
            {"timeline": "\#(FramesVersion.current)", "duration": 4, "storyline": [\#
            {"place": "storyline[0]#intro", "id": "intro", "kind": "video", "media": "/abs/short.mp4", "page": null, "edit": [0, 2], "drawn": [0, 2.5], "clip": [1, 3], "source": [1, 3], "sound": null, "speed": 1, "timeRemap": false, "transition": null, "fps": null, "instant": null, "clock": {"clip": null, "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "media", "clip": "storyline[0]#intro"}, "motion": null}, \#
            {"place": "storyline[1]", "id": null, "kind": "solid", "media": null, "page": null, "edit": [2, 4], "drawn": [1.5, 4], "clip": [0, 2], "source": null, "sound": null, "speed": 1, "timeRemap": false, "transition": {"preset": null, "seconds": 1}, "fps": null, "instant": null, "clock": {"clip": null, "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "output", "clip": null}, "motion": null}], \#
            "clips": [\#
            {"place": "storyline[0]#intro.connected[0]", "id": null, "kind": "rect", "media": null, "page": null, "visible": [0, 2], "uncovered": [], "held": [], "source": null, "sound": null, "lane": 1, "storyline": "storyline[0]#intro", "parent": "storyline[0]#intro", "animation": {"entrance": {"preset": null, "seconds": 0.25}, "loop": {"preset": null, "period": 1}, "exit": {"preset": null, "seconds": 0.25}, "by": null, "stagger": null, "order": null}, "fps": null, "instant": null, "clock": {"clip": null, "origin": 0, "speed": 1}, "space": {"kind": "media", "clip": "storyline[0]#intro"}, "ownSpace": {"kind": "media", "clip": "storyline[0]#intro"}, "motion": null}, \#
            {"place": "clips[0]", "id": null, "kind": "title", "media": null, "page": null, "visible": [0, 4], "uncovered": [], "held": [], "source": null, "sound": null, "lane": 2, "storyline": null, "parent": null, "animation": {"entrance": {"preset": null, "seconds": 0.25}, "loop": null, "exit": null, "by": "word", "stagger": 0.12, "order": "forward"}, "fps": null, "instant": null, "clock": {"clip": null, "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "text", "clip": "clips[0]"}, "motion": null}]}
            """#
        #expect(report.machineOutput.written == expected)
        #expect(report.text.split(separator: "\n").last == "clips[0]  title  -  visible [0, 4)  source -  sound -  lane 2  parent -  animation 0.25s / - / -")
    }

    @Test("a title's `order` is written beside `by` and `stagger`, from the document and from its resolved document alike")
    func writesUnitOrder() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/short.mp4", "in": 1, "out": 3 } ],
              "clips": [ { "at": [0, 2], "kind": "title", "text": "Top", "style": "title", "animation": { "preset": "frames/pop", "by": "line", "stagger": 0.2, "order": "edges" } } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value)
        let resolvedReport = sut.report(of: resolved)

        // Then
        let animation = #"{"entrance": {"preset": "frames/pop", "seconds": 0.25}, "loop": null, "exit": null, "by": "line", "stagger": 0.2, "order": "edges"}"#
        let resolvedAnimation = #"{"entrance": {"preset": null, "seconds": 0.25}, "loop": null, "exit": null, "by": "line", "stagger": 0.2, "order": "edges"}"#
        #expect(report.machineOutput.written.contains(#""animation": \#(animation), "fps""#))
        #expect(resolvedReport.machineOutput.written.contains(#""animation": \#(resolvedAnimation), "fps""#))
    }

    @Test("a storyline page of a PDF has its media as the PDF's path and its page apart, a PDF of one page named as a file too")
    func writesPageMedia() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [
                { "kind": "media", "media": { "kind": "page", "file": "/abs/deck.pdf", "page": 3 }, "duration": 2 },
                { "kind": "media", "media": "/abs/logo.pdf", "duration": 1 }
              ] }
            """#)

        // When
        let report = try sut.report(of: value)
        let resolved = sut.report(of: try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable()))

        // Then
        let media = { (report: TimelineReport) in
            report.machineOutput.objectValue?["storyline"]?.arrayValue?.compactMap(\.objectValue).map { entry in
                [entry["kind"], entry["media"], entry["page"]]
            }
        }
        let expected: [[JSONValue?]] = [
            [.string("page"), .string("/abs/deck.pdf"), .number(3)],
            [.string("page"), .string("/abs/logo.pdf"), .number(1)]
        ]
        #expect(media(report) == expected)
        #expect(media(resolved) == expected)
        #expect(report.text.contains("/abs/deck.pdf page 3"))
    }

    @Test("a resolved compound clip reports its nested sequence, with places continued, and the source it pins")
    func nestsResolvedCompoundTimeline() throws {
        // Given
        let value = try Fixture.json(##"""
            { "kind": "sequence", "storyline": [
              { "kind": "media", "media": { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 2 } ],
                           "clips": [ { "kind": "title", "text": "a", "style": "title" } ] } }
            ] }
            """##)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = sut.report(of: resolved)
        let planned = try sut.report(of: value)

        // Then
        #expect(withoutClocks(report.machineOutput, dropping: ["source"]) == withoutClocks(planned.machineOutput, dropping: ["source"]))
        #expect(report.storyline.map(\.source) == [TimelineSource(start: 0, end: 2)])
        #expect(planned.storyline.map(\.source) == [TimelineSource(start: 0, end: nil)])
    }

    @Test("times and lengths are written to the nearest microsecond, in their shortest form, in both outputs")
    func roundsTimes() throws {
        // Given
        let value = try Fixture.json(##"""
            { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 0.1 }, { "kind": "solid", "color": "#FFFFFF", "duration": 0.2 } ] }
            """##)

        // When
        let report = try sut.report(of: value)

        // Then
        let output = report.machineOutput.objectValue
        #expect(report.duration != 0.3)
        #expect(output?["duration"] == .number(0.3))
        #expect(output?["storyline"]?.arrayValue?[1].objectValue?["edit"] == .array([.number(0.1), .number(0.3)]))
        #expect(report.text.hasPrefix("duration 0.3\n"))
        #expect(report.text.contains("edit [0.1, 0.3)"))
    }

    @Test("an entry whose media is a compound clip has nested, the timeline object of the document inside")
    func nestsCompoundTimeline() throws {
        // Given
        let value = try Fixture.json(##"""
            { "kind": "sequence", "storyline": [
              { "kind": "media", "media": { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 2 } ],
                           "clips": [ { "kind": "title", "text": "a", "style": "title" } ] } }
            ] }
            """##)

        // When
        let report = try sut.report(of: value)

        // Then
        let entry = try #require(report.machineOutput.objectValue?["storyline"]?.arrayValue?.first?.objectValue)
        let nested = try #require(entry["nested"]?.objectValue)
        #expect(entry["media"] == .null)
        #expect(entry["clip"] == .array([.number(0), .number(2)]))
        #expect(nested["timeline"] == .string(FramesVersion.current))
        #expect(nested["clips"]?.arrayValue?.first?.objectValue?["place"] == .string("storyline[0].media.clips[0]"))
    }

    @Test("every entry names its kind, its media by the pinned path, a pack media name and an image sequence included, its page and an image sequence's rate")
    func namesKindMediaAndPage() throws {
        // Given
        let directory = try PackDirectory()
        try directory.addPack("house")
        let leak = directory.installed.appendingPathComponent("house/media/leak.mov").path
        let mediaFacts = MediaFactTable(
            files: [
                leak: ProbedMedia.video(ProbedVideo(duration: 2, fps: 24, size: Size(width: 1080, height: 1920))),
                "/abs/card.png": ProbedMedia.image(ProbedImage(size: Size(width: 1080, height: 1350)))
            ],
            imageSequences: ["/abs/frames": Fixture.imageSequenceFiles],
            pages: Fixture.pages
        )
        let planner = DocumentPlanner(
            mediaFacts: mediaFacts,
            presets: Fixture.presets,
            shaper: Fixture.shaper,
            library: directory.library(mediaFacts: mediaFacts)
        )
        let sut = TimelineReporter(planner: planner)
        let value = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1080, 1920] },
              "storyline": [
                { "kind": "media", "media": { "kind": "imageSequence", "directory": "/abs/frames", "fps": 10 }, "in": 0, "out": 1,
                  "connected": [ { "kind": "media", "media": "house/leak.mov", "at": 0 } ] },
                { "kind": "media", "media": "/abs/card.png", "duration": 1 } ],
              "clips": [ { "kind": "media", "media": { "kind": "page", "file": "/abs/deck.pdf", "page": 3 }, "at": [0, 2] }, { "at": [0, 2], "kind": "title", "text": "Top", "style": "title" } ] }
            """#)

        // When
        let report = try sut.report(of: value)
        let resolved = sut.report(of: try ResolvedSequence(plan: planner.plan(value), hashes: FileHashTable()))

        // Then
        let entries = { (report: TimelineReport) -> [[JSONValue?]] in
            let output = report.machineOutput.objectValue
            return ["storyline", "clips"].flatMap { output?[$0]?.arrayValue?.compactMap(\.objectValue) ?? [] }
                .map { [$0["kind"], $0["media"], $0["page"], $0["fps"]] }
        }
        let expected: [[JSONValue?]] = [
            [.string("video"), .string("/abs/frames"), .null, .number(10)],
            [.string("image"), .string("/abs/card.png"), .null, .null],
            [.string("video"), .string(leak), .null, .null],
            [.string("page"), .string("/abs/deck.pdf"), .number(3), .null],
            [.string("title"), .null, .null, .null]
        ]
        #expect(entries(report) == expected)
        #expect(entries(resolved) == expected.map { [$0[0], $0[1], $0[2], .null] })
    }

    @Test("a template instance and a document named by its file have nested, with places continued and media by its pinned path")
    func nestsTemplateAndDocumentTimelines() throws {
        // Given
        let directory = try PackDirectory()
        try directory.addPack("house")
        try directory.write(
            #"{ "kind": "sequence", "params": { "clip": { "type": "video", "description": "the clip" } }, "storyline": [ { "kind": "media", "media": { "param": "clip" } } ] }"#,
            in: "house",
            at: "templates/leak.json"
        )
        try directory.write(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "house/leak.mov", "out": 1 } ] }"#, in: "house", at: "media/intro.json")
        let leak = directory.installed.appendingPathComponent("house/media/leak.mov").path
        let mediaFacts = MediaFactTable(files: [leak: ProbedMedia.video(ProbedVideo(duration: 2, fps: 24, size: Size(width: 1080, height: 1920)))])
        let sut = TimelineReporter(
            planner: DocumentPlanner(
                mediaFacts: mediaFacts,
                presets: Fixture.presets,
                shaper: Fixture.shaper,
                library: directory.library(mediaFacts: mediaFacts)
            )
        )
        let value = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [
              { "kind": "media", "media": { "kind": "template", "template": "house/leak", "args": { "clip": "house/leak.mov" } } },
              { "kind": "media", "media": "house/intro.json" }
            ] }
            """#)

        // When
        let report = try sut.report(of: value)

        // Then
        let expected = #"""
            {"timeline": "\#(FramesVersion.current)", "duration": 3, "storyline": [\#
            {"place": "storyline[0]", "id": null, "kind": "compound", "media": null, "page": null, "edit": [0, 2], "drawn": [0, 2], "clip": [0, 2], "source": [0, null], "sound": null, "speed": 1, "timeRemap": false, "transition": null, "fps": null, "instant": 0, "clock": {"clip": "storyline[0]", "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "media", "clip": "storyline[0]"}, "motion": null, "nested": \#
            {"timeline": "\#(FramesVersion.current)", "duration": 2, "storyline": [\#
            {"place": "storyline[0].media.storyline[0]", "id": null, "kind": "video", "media": "\#(leak)", "page": null, "edit": [0, 2], "drawn": [0, 2], "clip": [0, 2], "source": [0, null], "sound": null, "speed": 1, "timeRemap": false, "transition": null, "fps": null, "instant": 0, "clock": {"clip": "storyline[0].media.storyline[0]", "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "media", "clip": "storyline[0].media.storyline[0]"}, "motion": {"clip": "storyline[0].media.storyline[0]", "first": 0, "last": 2}}], "clips": []}}, \#
            {"place": "storyline[1]", "id": null, "kind": "compound", "media": null, "page": null, "edit": [2, 3], "drawn": [2, 3], "clip": [0, 1], "source": [0, null], "sound": null, "speed": 1, "timeRemap": false, "transition": null, "fps": null, "instant": 2, "clock": {"clip": "storyline[1]", "origin": 2, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "media", "clip": "storyline[1]"}, "motion": null, "nested": \#
            {"timeline": "\#(FramesVersion.current)", "duration": 1, "storyline": [\#
            {"place": "storyline[1].media.storyline[0]", "id": null, "kind": "video", "media": "\#(leak)", "page": null, "edit": [0, 1], "drawn": [0, 1], "clip": [0, 1], "source": [0, 1], "sound": null, "speed": 1, "timeRemap": false, "transition": null, "fps": null, "instant": 0, "clock": {"clip": "storyline[1].media.storyline[0]", "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "media", "clip": "storyline[1].media.storyline[0]"}, "motion": {"clip": "storyline[1].media.storyline[0]", "first": 0, "last": 1}}], "clips": []}}], \#
            "clips": []}
            """#
        #expect(report.machineOutput.written == expected)
    }

    @Test("a document a template passes on to another template keeps the theme of the document that wrote it")
    func keepsThemeOfPassedOnArgument() throws {
        // Given
        let directory = try PackDirectory()
        try directory.addPack("house")
        try directory.write(
            #"""
            { "kind": "sequence", "theme": { "defaults": { "transition": "frames/push-up" } },
              "params": { "body": { "type": "sequence", "description": "the body" } },
              "storyline": [ { "kind": "media", "media": { "kind": "template", "template": "house/inner", "args": { "body": { "param": "body" } } } } ] }
            """#,
            in: "house",
            at: "templates/outer.json"
        )
        try directory.write(
            #"{ "kind": "sequence", "params": { "body": { "type": "sequence", "description": "the body" } }, "storyline": [ { "kind": "media", "media": { "param": "body" } } ] }"#,
            in: "house",
            at: "templates/inner.json"
        )
        let sut = TimelineReporter(
            planner: DocumentPlanner(
                mediaFacts: Fixture.mediaFacts,
                presets: Fixture.presets,
                shaper: Fixture.shaper,
                library: directory.library()
            )
        )
        let value = try Fixture.json(##"""
            { "kind": "sequence", "theme": { "defaults": { "transition": "frames/flash" } },
              "storyline": [ { "kind": "media", "media": { "kind": "template", "template": "house/outer", "args": { "body":
                { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 2 }, { "kind": "solid", "color": "#FFFFFF", "duration": 2 } ] }
              } } } ] }
            """##)

        // When
        let report = try sut.report(of: value)

        // Then
        let outer = report.machineOutput.objectValue?["storyline"]?.arrayValue?.first?.objectValue?["nested"]?.objectValue
        let inner = outer?["storyline"]?.arrayValue?.first?.objectValue?["nested"]?.objectValue
        let body = inner?["storyline"]?.arrayValue?.first?.objectValue?["nested"]?.objectValue
        let entry = try #require(body?["storyline"]?.arrayValue?.last?.objectValue)
        #expect(entry["place"] == .string("storyline[0].media.storyline[0].media.storyline[0].media.storyline[1]"))
        #expect(entry["transition"]?.objectValue?["preset"] == .string("frames/flash"))
    }

    @Test("a document a template wraps in its own before passing it on keeps the theme of the document that wrote it")
    func keepsThemeOfWrappedArgument() throws {
        // Given
        let directory = try PackDirectory()
        try directory.addPack("house")
        try directory.write(
            ##"""
            { "kind": "sequence", "theme": { "defaults": { "transition": "frames/push-up" } },
              "params": { "body": { "type": "sequence", "description": "the body" } },
              "storyline": [ { "kind": "media", "media": { "kind": "template", "template": "house/inner", "args": { "body":
                { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 2 }, { "kind": "media", "media": { "param": "body" } } ] }
              } } } ] }
            """##,
            in: "house",
            at: "templates/outer.json"
        )
        try directory.write(
            #"{ "kind": "sequence", "params": { "body": { "type": "sequence", "description": "the body" } }, "storyline": [ { "kind": "media", "media": { "param": "body" } } ] }"#,
            in: "house",
            at: "templates/inner.json"
        )
        let sut = TimelineReporter(
            planner: DocumentPlanner(
                mediaFacts: Fixture.mediaFacts,
                presets: Fixture.presets,
                shaper: Fixture.shaper,
                library: directory.library()
            )
        )
        let value = try Fixture.json(##"""
            { "kind": "sequence", "theme": { "defaults": { "transition": "frames/flash" } },
              "storyline": [ { "kind": "media", "media": { "kind": "template", "template": "house/outer", "args": { "body":
                { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 2 }, { "kind": "solid", "color": "#FFFFFF", "duration": 2 } ] }
              } } } ] }
            """##)

        // When
        let report = try sut.report(of: value)

        // Then
        let outer = report.machineOutput.objectValue?["storyline"]?.arrayValue?.first?.objectValue?["nested"]?.objectValue
        let inner = outer?["storyline"]?.arrayValue?.first?.objectValue?["nested"]?.objectValue
        let wrapper = inner?["storyline"]?.arrayValue?.first?.objectValue?["nested"]?.objectValue
        let wrapperEntry = try #require(wrapper?["storyline"]?.arrayValue?.last?.objectValue)
        let body = wrapperEntry["nested"]?.objectValue
        let bodyEntry = try #require(body?["storyline"]?.arrayValue?.last?.objectValue)
        #expect(wrapperEntry["transition"]?.objectValue?["preset"] == .string("frames/push-up"))
        #expect(bodyEntry["place"] == .string("storyline[0].media.storyline[0].media.storyline[0].media.storyline[1].media.storyline[1]"))
        #expect(bodyEntry["transition"]?.objectValue?["preset"] == .string("frames/flash"))
    }

    @Test("the text output gives one line per clip, for people")
    func writesText() throws {
        // Given
        let value = try Fixture.json(document)

        // When
        let report = try sut.report(of: value)

        // Then
        #expect(report.text.split(separator: "\n") == [
            "duration 4",
            "storyline[0]#intro  video  /abs/short.mp4  edit [0, 2)  drawn [0, 2.5)  clip [1, 3)  source [1, 3]  sound -  speed 1  transition none",
            "storyline[1]  solid  -  edit [2, 4)  drawn [1.5, 4)  clip [0, 2)  source -  sound -  speed 1  transition frames/flash 1",
            "storyline[0]#intro.connected[0]  rect  -  visible [0, 2)  source -  sound -  lane 1  parent storyline[0]#intro  animation frames/pulse / frames/pulse / frames/pulse",
            "clips[0]  title  -  visible [0, 4)  source -  sound -  lane 2  parent -  animation frames/pop / - / -",
            "clips[1]  audio  /abs/ding.wav  visible [1, 2.5)  source [0, media end]  sound -  lane -  parent -  animation none"
        ])
    }

    @Test(
        "sound is the range a storyline clip's or visual media clip's sound plays over, its split applied, from a document and resolved"
    )
    func reportsSound() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [
                { "kind": "media", "media": "/abs/run.mp4", "in": 0, "out": 4, "split": { "after": 1 },
                  "connected": [ { "kind": "media", "media": "/abs/run.mp4", "at": [1, 3], "in": 2, "split": { "before": 1 } }, { "kind": "media", "media": "/abs/short.mp4", "at": [0, 1] } ] },
                { "kind": "media", "media": "/abs/run.mp4", "in": 4, "out": 8 },
                { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2 } ],
              "clips": [ { "kind": "audio", "media": "/abs/bgm.m4a", "at": [0, 2] }, { "kind": "audio", "media": "/abs/run.mp4", "at": [0, 2] } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value)

        // Then
        let range = { (start: Double, end: Double) in JSONValue.array([.number(start), .number(end)]) }
        let storyline = report.machineOutput.objectValue?["storyline"]?.arrayValue?.compactMap(\.objectValue) ?? []
        let clips = report.machineOutput.objectValue?["clips"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(storyline.map { $0["sound"] } == [range(0, 5), range(4, 8), .null])
        #expect(clips.map { $0["sound"] } == [range(0, 3), .null, .null, .null])
        #expect(report.text.split(separator: "\n")[1].contains("  clip [0, 4)  source [0, 4]  sound [0, 5)  "))
        #expect(sut.report(of: resolved).storyline.map(\.sound) == report.storyline.map(\.sound))
        #expect(sut.report(of: resolved).clips.map(\.sound) == [TimeRange(start: 0, end: 3), nil])
    }

    @Test("a connected clip names the storyline clip it belongs to, apart from the clip it is parented to")
    func reportsStorylineApartFromParent() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [ { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2,
                "connected": [ { "id": "box", "at": [0, 1], "kind": "rect", "fill": "#FFFFFF", "area": [0, 0, 10, 10] },
                               { "at": [0, 1], "kind": "title", "text": "a", "style": "title", "lane": 3, "parent": "box", "position": [0, 0] } ] } ] }
            """#)

        // When
        let report = try sut.report(of: value)

        // Then
        let entries = report.machineOutput.objectValue?["clips"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(entries.map { $0["storyline"] } == [.string("storyline[0]"), .string("storyline[0]")])
        #expect(entries.map { $0["parent"] } == [.null, .string("storyline[0].connected[0]#box")])
        #expect(report.text.split(separator: "\n").last
            == "storyline[0].connected[1]  title  -  visible [0, 1)  source -  sound -  lane 3  parent storyline[0].connected[0]#box  animation none")
    }

    @Test("a time-remapped storyline clip reports that it is remapped in place of its speed, and timeRemap true")
    func reportsTimeRemap() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [
              { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2, "keyframes": [ { "at": 0, "timeRemap": 3 }, { "at": 2, "timeRemap": 1 } ] },
              { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2 } ] }
            """#)

        // When
        let report = try sut.report(of: value)

        // Then
        let entries = report.machineOutput.objectValue?["storyline"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(entries.map { $0["timeRemap"] } == [.bool(true), .bool(false)])
        #expect(entries.map { $0["speed"] } == [.number(1), .number(1)])
        let lines = report.text.split(separator: "\n").dropFirst()
        #expect(lines.map { $0.contains("  time-remapped  ") } == [true, false])
        #expect(lines.map { $0.contains("  speed 1  ") } == [false, true])
    }

    @Test("a rect area, a motion, a title and a shape report, with the window its motion leaves")
    func reportsAreasAndMotion() throws {
        // Given
        let value = try Fixture.json(withMotion)

        // When
        let report = try sut.report(of: value)

        // Then
        let expected = #"""
            {"timeline": "\#(FramesVersion.current)", "duration": 2, "storyline": [\#
            {"place": "storyline[0]#footage", "id": "footage", "kind": "video", "media": "/abs/footage.mp4", "page": null, "edit": [0, 2], "drawn": [0, 2], "clip": [1, 3], "source": [1, 3], "sound": null, "speed": 1, "timeRemap": false, "transition": null, "fps": null, "instant": 0, "clock": {"clip": "storyline[0]#footage", "origin": -1, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "media", "clip": "storyline[0]#footage"}, "motion": {"clip": "storyline[0]#footage", "first": 1, "last": 3}}], \#
            "clips": [\#
            {"place": "storyline[0]#footage.connected[0]", "id": null, "kind": "rect", "media": null, "page": null, "visible": [0.5, 1], "uncovered": [], "held": [], "source": null, "sound": null, "lane": 1, "storyline": "storyline[0]#footage", "parent": "storyline[0]#footage", "animation": null, "fps": null, "instant": 0.5, "clock": {"clip": "storyline[0]#footage", "origin": -1, "speed": 1}, "space": {"kind": "media", "clip": "storyline[0]#footage"}, "ownSpace": {"kind": "media", "clip": "storyline[0]#footage"}, "motion": {"clip": "storyline[0]#footage", "first": 1, "last": 3}}, \#
            {"place": "clips[0]", "id": null, "kind": "title", "media": null, "page": null, "visible": [0, 2], "uncovered": [], "held": [], "source": null, "sound": null, "lane": 1, "storyline": null, "parent": null, "animation": null, "fps": null, "instant": 0, "clock": {"clip": null, "origin": 0, "speed": 1}, "space": {"kind": "output", "clip": null}, "ownSpace": {"kind": "text", "clip": "clips[0]"}, "motion": null}]}
            """#
        #expect(report.machineOutput.written == expected)
    }

    @Test("a clip's parent is reported by its place, a storyline clip or any other clip, from a document and resolved")
    func reportsParentPlaces() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "id": "shot", "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2,
                "connected": [ { "id": "bar", "kind": "rect", "stroke": { "width": 8 }, "area": [0, 0, 100, 20], "parent": "shot" } ] } ],
              "clips": [ { "at": [0, 2], "kind": "title", "text": "a", "style": "title", "parent": "bar", "position": [10, 10] },
                         { "at": [0, 2], "kind": "title", "text": "b", "style": "title" } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let planned = try sut.report(of: value)
        let read = sut.report(of: resolved)

        // Then
        let parents = ["storyline[0]#shot", "storyline[0]#shot.connected[0]#bar", nil]
        #expect(planned.clips.map(\.parent) == parents)
        #expect(read.clips.map(\.parent) == parents)
    }

    @Test("held gives a child of a null with motion the ranges inside its visible window where the null is left out")
    func reportsHeldUnderParentLeftOut() throws {
        // Given
        let value = try Fixture.json(withHeldChain)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let planned = try sut.report(of: value)
        let read = sut.report(of: resolved)

        // Then
        for report in [planned, read] {
            let carrier = try #require(entries(of: report).first { $0["id"] == .string("carrier") })
            let box = try #require(entries(of: report).first { $0["id"] == .string("box") })
            #expect(carrier["visible"]?.written == "[0, 1.6]")
            #expect(carrier["uncovered"]?.written == "[[0.6, 0.9]]")
            #expect(carrier["held"]?.written == "[]")
            #expect(box["visible"]?.written == "[0.7, 1.8]")
            #expect(box["held"]?.written == "[[0.7, 0.9], [1.6, 1.8]]")
            #expect(report.text.contains("  visible [0.7, 1.8)  held [0.7, 0.9) [1.6, 1.8)  source -  sound -  "))
        }
    }

    @Test("held gives a grandchild the ranges where any clip up its chain is not shown, through a parent without motion")
    func reportsHeldThroughChain() throws {
        // Given
        let value = try Fixture.json(withHeldChain)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let planned = try sut.report(of: value)
        let read = sut.report(of: resolved)

        // Then
        for report in [planned, read] {
            let middle = try #require(entries(of: report).first { $0["id"] == .string("middle") })
            let leaf = try #require(entries(of: report).first { $0["id"] == .string("leaf") })
            #expect(middle["held"]?.written == "[[0.6, 0.9]]")
            #expect(leaf["visible"]?.written == "[0.7, 1.8]")
            #expect(leaf["held"]?.written == "[[0.7, 0.9], [1, 1.8]]")
        }
    }

    @Test("held is empty for a clip without a parent, and a child of a storyline clip is held outside its drawn range")
    func reportsHeldOutsideStorylineParent() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "storyline": [ { "id": "shot", "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2 },
                                                 { "kind": "solid", "color": "#000000", "duration": 2 } ],
              "clips": [ { "id": "plain", "at": [0, 3], "kind": "title", "text": "a", "style": "title" },
                         { "id": "label", "at": [1, 3], "kind": "title", "text": "b", "style": "title", "parent": "shot", "position": [10, 10] } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let planned = try sut.report(of: value)
        let read = sut.report(of: resolved)

        // Then
        for report in [planned, read] {
            #expect(report.clips.map(\.held) == [[], [TimeRange(start: 2, end: 3)]])
            #expect(report.text.contains("clips[0]#plain  title  -  visible [0, 3)  source -  sound -  "))
            #expect(report.text.contains("clips[1]#label  title  -  visible [1, 3)  held [2, 3)  source -  sound -  "))
        }
    }

    @Test("timeline stops wherever resolve stops, with the same message")
    func stopsWithPlan() throws {
        // Given
        let value = try Fixture.json(#"{ "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "transition": "frames/flash" } ] }"#)

        // When, Then
        let error = #expect(throws: ResolveError.self) { try sut.report(of: value) }
        #expect(error == .transitionOnFirstClip(place: Place(components: [.key("storyline"), .index(0, id: nil), .key("transition")]), kind: .clip(.media(.video))))
    }

    @Test(
        "timeline at a time gives each clip's clip time and the frame its time map shows, inside its window and outside it",
        arguments: [
            (-1, [-1.5, -1.5], [0, 3, 0, 0]),
            (0.3, [1.1, -0.2], [1, 3, 0, 0]),
            (1.8, [4.1, 1.3], [1.5, 1, 1, 1]),
            (2.2, [4.9, 1.7], [1.5, 1, 0.5, 1.5]),
            (10, [20.5, 9.5], [1.5, 1, 0.5, 1.5])
        ] as [(Double, [Double], [Double])]
    )
    func reportsTimeMapsAtTime(
        time: Double,
        clipTimes: [Double],
        mediaTimes: [Double]
    ) throws {
        // Given
        let value = try Fixture.json(timeMapped)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value, at: time)
        let resolvedReport = sut.report(of: resolved, at: time)

        // Then
        let output = report.machineOutput.objectValue
        let storyline = output?["storyline"]?.arrayValue?.compactMap(\.objectValue) ?? []
        let clips = output?["clips"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(output?["time"] == .number(time))
        #expect(storyline.map { $0["clipTime"]?.numberValue } == clipTimes)
        #expect((storyline + clips).map { $0["mediaTime"]?.numberValue } == mediaTimes)
        #expect(clips.allSatisfy { $0["clipTime"] == nil })
        #expect(withoutClocks(resolvedReport.machineOutput) == withoutClocks(report.machineOutput))
    }

    @Test("timeline at a time gives a clip without media no media time, and without a time no clip time or media time")
    func reportsNoMediaTime() throws {
        // Given
        let value = try Fixture.json(document)

        // When
        let report = try sut.report(of: value, at: 1)
        let untimed = try sut.report(of: value)

        // Then
        let entries = { (report: TimelineReport) in
            let output = report.machineOutput.objectValue
            return ["storyline", "clips"].flatMap { output?[$0]?.arrayValue?.compactMap(\.objectValue) ?? [] }
        }
        #expect(entries(report).map { $0["mediaTime"] } == [.number(2), .null, .null, .null, .number(0)])
        #expect(entries(untimed).allSatisfy { $0["clipTime"] == nil && $0["mediaTime"] == nil })
        #expect(untimed.machineOutput.objectValue?["time"] == nil)
        #expect(report.text.split(separator: "\n").prefix(3) == [
            "duration 4",
            "at 1",
            "storyline[0]#intro  video  /abs/short.mp4  edit [0, 2)  drawn [0, 2.5)  clip [1, 3)  source [1, 3]  sound -  speed 1  transition none  clip time 2  media time 2  box [0, 0, 1080, 1920] on [[0, 0], [1080, 0], [1080, 1920], [0, 1920]]  masks none"
        ])
    }

    @Test("timeline at a time reports a compound clip's nested document at the nested time its clip shows")
    func reportsNestedTimeline() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [
              { "kind": "media", "media": { "kind": "sequence", "format": { "size": [1080, 1920] }, "storyline": [ { "kind": "media", "media": "/abs/leak.mov", "in": 0, "out": 2 } ] },
                "in": 0.5, "out": 1.5 } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value, at: 0.2)
        let before = try sut.report(of: value, at: -1)

        // Then
        let times = { (report: TimelineReport) -> [Double?] in
            let entry = report.machineOutput.objectValue?["storyline"]?.arrayValue?.first?.objectValue
            let nested = entry?["nested"]?.objectValue
            let inner = nested?["storyline"]?.arrayValue?.first?.objectValue
            return [entry?["clipTime"], entry?["mediaTime"], nested?["time"], inner?["clipTime"], inner?["mediaTime"]]
                .map { $0?.numberValue }
        }
        #expect(times(report) == [0.7, 0.7, 0.7, 0.7, 0.5])
        #expect(times(before) == [-0.5, 0, 0, 0, 0])
        #expect(withoutClocks(sut.report(of: resolved, at: 0.2).machineOutput) == withoutClocks(report.machineOutput))
    }

    @Test(
        "timeline at a time gives a clip with frameBlending the next frame's media time and its weight where it mixes, and null where it shows one frame or has no key",
        arguments: [
            (0.5, ["storyline[0]": [0.5, 0.5], "storyline[0].connected[0]": [0.5, 0.5], "storyline[0].connected[1]": [], "clips[0]": [0.3, 0.5]]),
            (1, ["storyline[0]": [], "storyline[0].connected[0]": [], "storyline[0].connected[1]": [], "clips[0]": []])
        ] as [(Double, [String: [Double]])]
    )
    func reportsFrameBlend(
        time: Double,
        frameBlends: [String: [Double]]
    ) throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1920, 1080] },
              "storyline": [ { "kind": "media", "media": "/abs/leak.mov", "in": 0, "out": 1, "speed": 0.5, "frameBlending": true, "connected": [
                { "at": [0, 2], "kind": "media", "media": "/abs/leak.mov", "in": 0, "out": 1, "speed": 0.5, "frameBlending": true },
                { "at": [0, 2], "kind": "media", "media": "/abs/leak.mov", "in": 0, "out": 1, "speed": 0.5 } ] } ],
              "clips": [ { "at": [0, 2], "kind": "media", "media": { "kind": "imageSequence", "directory": "/abs/frames", "fps": 10 },
                "in": 0, "out": 1, "speed": 0.5, "frameBlending": true } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value, at: time)
        let resolvedReport = sut.report(of: resolved, at: time)

        // Then
        // A `frameBlend` is written here as its `mediaTime` and `weight`, and `null` as no value. The resolved document's
        // report is compared by its `frameBlend` alone, since its image sequence entry writes `fps` `null`.
        let written = Dictionary(
            entries(of: report).compactMap { entry -> (String, [Double])? in
                guard let place = entry["place"]?.stringValue, let blend = entry["frameBlend"] else { return nil }

                let members = blend.objectValue.map { [$0["mediaTime"]?.numberValue, $0["weight"]?.numberValue] } ?? []
                return (place, members.compactMap { $0 })
            },
            uniquingKeysWith: { first, _ in first }
        )
        #expect(written == frameBlends)
        #expect(entries(of: report).allSatisfy { $0["frameBlend"] == .null || $0["frameBlend"]?.objectValue?.keys == ["mediaTime", "weight"] })
        #expect(entries(of: resolvedReport).map { $0["frameBlend"] } == entries(of: report).map { $0["frameBlend"] })
    }

    @Test("timeline at a time gives a drawn clip the media time evaluate names for the frame it draws, and one that draws nothing a media time too")
    func agreesWithEvaluation() throws {
        // Given
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(Fixture.json(timeMapped)), hashes: FileHashTable())

        // When
        let report = sut.report(of: resolved, at: 1.2)
        let evaluation = try EvaluationReporter().report(of: resolved, at: 1.2)

        // Then
        let entries = report.storyline.map { ($0.place, $0.time?.mediaTime) } + report.clips.map { ($0.place, $0.time?.mediaTime) }
        let drawn = Dictionary(
            evaluation.items.compactMap { item in item.frame.flatMap { frame in item.origin.map { ($0.place, frame.mediaTime) } } },
            uniquingKeysWith: { first, _ in first }
        )
        #expect(entries.map { $0.1 } == [1.5, 2, 0.5, 0.5])
        #expect(drawn == ["storyline[1]": 2, "storyline[1].connected[0]": 0.5, "storyline[1].connected[1]": 0.5])
        #expect(entries.filter { drawn[$0.0] != nil }.allSatisfy { drawn[$0.0] == $0.1 })
    }

    @Test("every entry gives its instant and the clock of the times it writes, a storyline, a connected and a sequence clip's")
    func reportsInstantsAndClocks() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1080, 1920] },
              "storyline": [
                { "kind": "media", "media": "/abs/short.mp4", "in": 1, "out": 3 },
                { "kind": "media", "media": "/abs/leak.mov", "in": 0.5, "out": 1.5, "speed": 2,
                  "connected": [ { "at": [1, 1.4], "kind": "title", "text": "a", "style": "title" }, { "kind": "title", "text": "b", "style": "title" } ] } ],
              "clips": [ { "at": [1, 2], "kind": "title", "text": "c", "style": "title" }, { "kind": "title", "text": "d", "style": "title" } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value)
        let resolvedReport = sut.report(of: resolved)

        // Then
        let clock = { (clip: String?, origin: Double, speed: Double) -> JSONValue in
            .object(JSONObject(members: [
                JSONMember(key: "clip", value: clip.map(JSONValue.string) ?? .null),
                JSONMember(key: "origin", value: .number(origin)),
                JSONMember(key: "speed", value: .number(speed))
            ]))
        }
        #expect(entries(of: report).map { $0["instant"] } == [0, 2, 2.25, 2, 1, 0].map(JSONValue.number))
        #expect(entries(of: report).map { $0["clock"] } == [
            clock("storyline[0]", -1, 1),
            clock("storyline[1]", 1.75, 2),
            clock("storyline[1]", 1.75, 2),
            clock("storyline[1]", 1.75, 2),
            clock(nil, 0, 1),
            clock(nil, 0, 1)
        ])
        #expect(entries(of: resolvedReport).allSatisfy { $0["instant"] == .null && $0["clock"] == clock(nil, 0, 1) })
    }

    @Test("every entry gives the space its coordinates are written in and the space of its crop and mask, through every kind of parent")
    func reportsSpaces() throws {
        // Given
        let value = try Fixture.json(##"""
            { "kind": "sequence", "format": { "size": [1080, 1920] },
              "storyline": [
                { "id": "shot", "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2,
                  "connected": [ { "id": "pip", "kind": "media", "media": "/abs/leak.mov", "parent": "shot", "position": [100, 100] } ] },
                { "id": "black", "kind": "solid", "color": "#000000", "duration": 2 } ],
              "clips": [
                { "id": "ring", "at": [0, 2], "kind": "rect", "stroke": { "width": 8 }, "area": [10, 10, 50, 50], "parent": "pip" },
                { "id": "label", "at": [0, 2], "kind": "title", "text": "a", "style": "title", "parent": "ring", "position": [10, 10] },
                { "at": [0, 2], "kind": "rect", "stroke": { "width": 8 }, "width": 40, "height": 20, "parent": "label", "position": [0, 0] },
                { "id": "card", "at": [0, 2], "kind": "title", "text": "b", "style": "title", "parent": "pip", "cornerPin": [[0, 0], [100, 0], [100, 50], [0, 50]] },
                { "at": [0, 2], "kind": "title", "text": "c", "style": "title", "parent": "card", "position": [5, 5] },
                { "at": [2, 4], "kind": "title", "text": "d", "style": "title", "parent": "black", "position": [5, 5] },
                { "at": [0, 2], "kind": "title", "text": "e", "style": "title" },
                { "at": 0, "kind": "audio", "media": "/abs/ding.wav" } ] }
            """##)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value)
        let resolvedReport = sut.report(of: resolved)

        // Then
        let space = { (kind: String, clip: String?) -> JSONValue in
            .object(JSONObject(members: [
                JSONMember(key: "kind", value: .string(kind)),
                JSONMember(key: "clip", value: clip.map(JSONValue.string) ?? .null)
            ]))
        }
        let shot = space("media", "storyline[0]#shot")
        let pip = space("media", "storyline[0]#shot.connected[0]#pip")
        let label = space("box", "clips[1]#label")
        let output = space("output", nil)
        let expected: [[JSONValue?]] = [
            [output, shot],
            [output, output],
            [shot, pip],
            [pip, pip],
            [pip, space("text", "clips[1]#label")],
            [label, space("box", "clips[2]")],
            [pip, space("text", "clips[3]#card")],
            [pip, space("text", "clips[4]")],
            [output, space("text", "clips[5]")],
            [output, space("text", "clips[6]")],
            [.null, .null]
        ]
        #expect(entries(of: report).map { [$0["space"], $0["ownSpace"]] } == expected)
        #expect(entries(of: resolvedReport).map { [$0["space"], $0["ownSpace"]] } == Array(expected.dropLast()))
    }

    @Test("every entry gives the clip whose video is the motion's media, its own or its parent's, and none where there is no video for a motion to lie on")
    func reportsMotionMedia() throws {
        // Given
        let value = try Fixture.json(##"""
            { "kind": "sequence", "format": { "size": [1080, 1920] },
              "storyline": [
                { "id": "shot", "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2,
                  "connected": [ { "id": "pip", "kind": "media", "media": "/abs/leak.mov", "parent": "shot", "position": [100, 100] } ] },
                { "id": "black", "kind": "solid", "color": "#000000", "duration": 2 } ],
              "clips": [
                { "id": "ring", "at": [0, 2], "kind": "rect", "stroke": { "width": 8 }, "area": [10, 10, 50, 50], "parent": "pip" },
                { "id": "label", "at": [0, 2], "kind": "title", "text": "a", "style": "title", "parent": "ring", "position": [10, 10] },
                { "id": "card", "at": [0, 2], "kind": "title", "text": "b", "style": "title", "parent": "pip", "cornerPin": [[0, 0], [100, 0], [100, 50], [0, 50]] },
                { "at": [0, 2], "kind": "title", "text": "c", "style": "title", "parent": "card", "position": [5, 5] },
                { "at": [2, 4], "kind": "title", "text": "d", "style": "title", "parent": "black", "position": [5, 5] },
                { "at": [0, 2], "kind": "title", "text": "e", "style": "title" },
                { "at": 0, "kind": "audio", "media": "/abs/ding.wav" } ] }
            """##)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value)
        let resolvedReport = sut.report(of: resolved)

        // Then
        let shot = JSONValue.string("storyline[0]#shot")
        let pip = JSONValue.string("storyline[0]#shot.connected[0]#pip")
        let expected: [JSONValue?] = [shot, nil, pip, pip, nil, pip, nil, nil, nil, nil]
        #expect(entries(of: report).map { $0["motion"]?.objectValue?["clip"] } == expected)
        #expect(entries(of: resolvedReport).allSatisfy { $0["motion"] == .null })
    }

    @Test("a storyline clip with a corner pin gives no motion's media, since it is placed in the frame and a motion on it stops")
    func reportsNoMotionOnStorylineCornerPin() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1080, 1920] },
              "storyline": [ { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2, "cornerPin": [[0, 0], [100, 0], [100, 50], [0, 50]] } ] }
            """#)

        // When
        let report = try sut.report(of: value)

        // Then
        #expect(entries(of: report).map { $0["motion"] } == [.null])
    }

    @Test("motion gives the first and the last frame a clip's time map shows over its window, speed, timeRemap and loop applied")
    func reportsMotionFrames() throws {
        // Given
        let value = try Fixture.json(timeMapped)

        // When
        let report = try sut.report(of: value)

        // Then
        let motion = { (clip: String, first: Double, last: Double) -> JSONValue in
            .object(JSONObject(members: [
                JSONMember(key: "clip", value: .string(clip)),
                JSONMember(key: "first", value: .number(first)),
                JSONMember(key: "last", value: .number(last))
            ]))
        }
        #expect(entries(of: report).map { $0["motion"] } == [
            motion("storyline[0]", 0.5, 1.5),
            motion("storyline[1]", 1, 3),
            motion("storyline[1].connected[0]", 0.5, 1),
            motion("storyline[1].connected[1]", 0.5, 1)
        ])
    }

    @Test("timeline at a time gives each clip's box in its own space with the quad it lies on in output pixels, and each mask's quad")
    func reportsBoxesAndMasks() throws {
        // Given
        let value = try Fixture.json(placed)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value, at: 0.5)
        let resolvedReport = sut.report(of: resolved, at: 0.5)

        // Then
        let boxes = entries(of: report).map { $0["box"] }
        #expect(boxes == [
            box([0, -100, 1000, 1000], [[0, 0], [1000, 0], [1000, 1000], [0, 1000]]),
            box([100, 100, 200, 100], [[100, 200], [300, 200], [300, 300], [100, 300]]),
            box([0, 0, 100, 50], [[525, 450], [525, 550], [475, 550], [475, 450]]),
            box([0, 0, 1000, 800], [[0, 50], [500, 50], [500, 450], [0, 450]]),
            box([0, 0, 100, 100], [[10, 10], [110, 20], [100, 120], [20, 110]]),
            .null
        ])
        #expect(entries(of: report).map { $0["masks"] } == [
            .array([]),
            .null,
            .array([]),
            .array([quad([[0, 50], [250, 50], [250, 250], [0, 250]])]),
            .array([]),
            .null
        ])
        #expect(entries(of: resolvedReport).map { $0["box"] } == Array(boxes.dropLast()))
    }

    @Test("timeline at a time outside a clip's window gives its box as the values it holds at the window's edge")
    func reportsHeldBox() throws {
        // Given
        let value = try Fixture.json(##"""
            { "kind": "sequence", "format": { "size": [1000, 1000] },
              "storyline": [ { "kind": "media", "media": "/abs/page.png", "duration": 4 } ],
              "clips": [
                { "at": [0, 1], "kind": "rect", "fill": "#FFFFFF", "width": 50, "height": 50,
                  "keyframes": [ { "at": 0, "position": [100, 100] }, { "at": 0.5, "position": [200, 100] } ] } ] }
            """##)

        // When
        let before = try sut.report(of: value, at: -1)
        let after = try sut.report(of: value, at: 3)

        // Then
        #expect(entries(of: before).last?["box"] == box([0, 0, 50, 50], [[75, 75], [125, 75], [125, 125], [75, 125]]))
        #expect(entries(of: after).last?["box"] == box([0, 0, 50, 50], [[175, 75], [225, 75], [225, 125], [175, 125]]))
    }

    @Test("timeline at a time gives a media clip with its motion on its own media its crop carried by the motion, its box where its position puts it")
    func reportsCropCarriedOnOwnMedia() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1000, 1000] },
              "storyline": [ { "kind": "media", "media": "/abs/page.png", "duration": 3 } ],
              "clips": [ { "at": [0, 2], "kind": "media", "media": "/abs/footage.mp4", "width": 300, "height": 300, "position": [500, 500],
                           "crop": [100, 100, 200, 200], "motion": \#(movingMotion(from: Point(x: 200, y: 200))) } ] }
            """#)

        // When
        let report = try sut.report(of: value, at: 1)

        // Then
        #expect(entries(of: report).last?["box"] == box([150, 120, 200, 200], [[350, 350], [650, 350], [650, 650], [350, 650]]))
    }

    @Test("timeline at a time gives a child of a parent with `motion` its box carried by the parent's motion, and the parent its own")
    func reportsChildOfParentWithMotion() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence", "format": { "size": [1440, 1080] },
              "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "connected": [
                { "id": "carrier", "at": [0, 2], "kind": "null", "parent": "footage", "area": [100, 100, 200, 40],
                  "motion": \#(movingMotion(from: Point(x: 200, y: 120))) },
                { "id": "child", "at": [0, 2], "kind": "rect", "fill": "#FFFFFF", "parent": "carrier", "area": [110, 110, 20, 10] } ] } ] }
            """#)

        // When
        let report = try sut.report(of: value, at: 1)

        // Then
        #expect(entries(of: report).map { $0["box"] }.suffix(2) == [
            box([100, 100, 200, 40], [[150, 120], [350, 120], [350, 160], [150, 160]]),
            box([110, 110, 20, 10], [[160, 130], [180, 130], [180, 140], [160, 140]])
        ])
    }

    @Test("timeline at a time gives an adjustment clip's masks and a placed shape's masks where evaluate draws them, bounded")
    func reportsMasksAsEvaluated() throws {
        // Given
        let value = try Fixture.json(##"""
            { "kind": "sequence", "format": { "size": [1000, 1000] },
              "storyline": [ { "kind": "media", "media": "/abs/page.png", "duration": 2 } ],
              "clips": [
                { "id": "warm", "at": [0, 2], "kind": "adjustment", "adjust": "frames/warm", "mask": [
                    { "kind": "ellipse", "area": [100, 200, 300, 100] },
                    { "kind": "path", "points": [[600, 100], [900, 150], [700, 400]], "mode": "subtract" } ] },
                { "id": "turned", "at": [0, 2], "kind": "rect", "fill": "#FFFFFF", "width": 200, "height": 100, "position": [500, 500],
                  "rotation": 30, "mask": { "kind": "rect", "area": [20, 10, 100, 50] } },
                { "id": "grown", "at": [0, 2], "kind": "rect", "fill": "#FFFFFF", "area": [100, 600, 200, 100], "scale": 2,
                  "mask": { "kind": "ellipse", "area": [150, 620, 50, 40] } } ] }
            """##)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value, at: 1)
        let items = Evaluator().displayList(of: resolved, at: 1).items

        // Then
        // Machine output gives a number to six decimals.
        for id in ["warm", "turned", "grown"] {
            let reported = try #require(entries(of: report).first { $0["id"] == .string(id) }?["masks"]?.arrayValue)
            let item = try #require(items.last { $0.origin?.id == id })
            let drawn = item.mask.map { Quad($0.geometry.bounds()).carried(by: $0.transform).corners }
            #expect(reported.count == drawn.count, "\(id)")
            for (quad, corners) in zip(reported, drawn) {
                let points = quad.arrayValue?.compactMap { $0.arrayValue?.compactMap(\.numberValue) } ?? []
                #expect(points.count == 4, "\(id)")
                #expect(zip(points, corners).allSatisfy { abs($0[0] - $1.x) < 1e-6 && abs($0[1] - $1.y) < 1e-6 }, "\(id)")
            }
        }
    }

    @Test("timeline at a time gives a clip inside a nested document its box in the nested sequence's output pixels")
    func reportsNestedBoxes() throws {
        // Given
        let value = try Fixture.json(nested)

        // When
        let report = try sut.report(of: value, at: 0.5)

        // Then
        let compound = try #require(entries(of: report).last)
        let inner = try #require(compound["nested"].flatMap { entries(of: $0) })
        #expect(compound["box"] == box([0, 0, 1920, 1080], [[0, 0], [960, 0], [960, 540], [0, 540]]))
        #expect(inner.map { $0["box"] } == [
            box([0, 0, 1920, 1080], [[0, 0], [1920, 0], [1920, 1080], [0, 1080]]),
            box([0, 0, 100, 50], [[10, 20], [110, 20], [110, 70], [10, 70]])
        ])
    }

    @Test("timeline nested at a place reports that sequence on its own clock, from the document and from its resolved document")
    func reportsNestedSequence() throws {
        // Given
        let value = try Fixture.json(nested)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value, at: -0.5, nested: "clips[0]#inner")
        let resolvedReport = try sut.report(of: resolved, nested: "clips[0]#inner", at: -0.5)

        // Then
        let output = report.machineOutput.objectValue
        #expect(output?["time"] == .number(-0.5))
        #expect(output?["duration"] == .number(2))
        #expect(entries(of: report).map { $0["place"] } == [
            .string("clips[0]#inner.media.storyline[0]#innerShot"),
            .string("clips[0]#inner.media.storyline[0]#innerShot.connected[0]#innerBox")
        ])
        #expect(entries(of: report).first?["clipTime"] == .number(0.5))
        #expect(entries(of: resolvedReport).map { $0["box"] } == entries(of: report).map { $0["box"] })
    }

    @Test("timeline nested at a place that holds no nested sequence stops, naming the place")
    func refusesNestedPlaceWithoutSequence() throws {
        // Given
        let value = try Fixture.json(nested)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // Then
        for place in ["storyline[0]", "clips[0]", "clips[0]#inner.media.storyline[0]#innerShot"] {
            #expect(throws: AnalysisError.notNested(place: place)) { try sut.report(of: value, nested: place) }
            #expect(throws: AnalysisError.notNested(place: place)) { try sut.report(of: resolved, nested: place) }
        }
    }

    @Test("a storyline clip's source is its clip range, or the values its timeRemap takes over its edit range, its end the out it writes, and the media's where it writes none or its media's end cuts it")
    func reportsStorylineSource() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [
                { "kind": "media", "media": "/abs/run.mp4", "in": 1, "out": 4 },
                { "kind": "media", "media": "/abs/run.mp4", "in": 2 },
                { "kind": "media", "media": "/abs/run.mp4", "in": 2, "out": 6, "speed": 2 },
                { "kind": "media", "media": "/abs/run.mp4", "out": 40 },
                { "kind": "media", "media": "/abs/run.mp4", "out": 2,
                  "keyframes": [ { "at": 0, "timeRemap": 5, "ease": "back-out" }, { "at": 2, "timeRemap": 9 } ] },
                { "kind": "media", "media": "/abs/run.mp4", "keyframes": [ { "at": 0, "timeRemap": 1 }, { "at": 1, "timeRemap": 2 } ] },
                { "kind": "media", "media": "/abs/card.png", "duration": 1 },
                { "kind": "solid", "color": "#000000", "duration": 1 } ] }
            """#)

        // When
        let report = try sut.report(of: value)

        // Then
        let sources = report.storyline.map(\.source)
        let overshoot = 5 + 4 * Ease.backOut.range(from: 0, to: 1).upperBound
        #expect(sources[0] == TimelineSource(start: 1, end: 4))
        #expect(sources[1] == TimelineSource(start: 2, end: nil))
        #expect(sources[2] == TimelineSource(start: 2, end: 6))
        #expect(sources[3] == TimelineSource(start: 0, end: nil))
        #expect(sources[4]?.start == 5)
        #expect(abs((sources[4]?.end ?? 0) - overshoot) < 1e-9)
        #expect(overshoot > 9)
        #expect(sources[5] == TimelineSource(start: 1, end: nil))
        #expect(sources[6] == nil)
        #expect(sources[7] == nil)
    }

    @Test("any other clip's source is in + (s - s0) × speed over its visible range, held at its out or wrapped by loop, its end the media's for a single start or a loop without out and for an out its media's end cuts")
    func reportsClipSource() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [ { "kind": "media", "media": "/abs/run.mp4", "out": 10, "speed": 2,
                "connected": [
                  { "kind": "media", "media": "/abs/run.mp4", "at": [1, 3], "in": 2, "speed": 2 },
                  { "kind": "media", "media": "/abs/run.mp4", "at": 2, "in": 1, "out": 3 },
                  { "kind": "media", "media": "/abs/run.mp4", "at": 2, "in": 1 },
                  { "kind": "media", "media": "/abs/run.mp4", "at": [0, 4], "in": 1, "out": 2, "loop": true },
                  { "kind": "media", "media": "/abs/run.mp4", "at": [0, 1], "in": 1, "out": 2, "loop": true },
                  { "kind": "media", "media": "/abs/run.mp4", "at": [0, 4], "in": 1, "loop": true },
                  { "kind": "media", "media": "/abs/run.mp4", "at": [0, 6], "in": 1, "out": 2 },
                  { "kind": "media", "media": "/abs/run.mp4", "in": 3 } ] } ],
              "clips": [
                { "kind": "media", "media": "/abs/run.mp4", "at": [0, 2],
                  "keyframes": [ { "at": 0, "timeRemap": 4 }, { "at": 2, "timeRemap": 2 } ] },
                { "kind": "audio", "media": "/abs/ding.wav", "at": 0 },
                { "kind": "media", "media": "/abs/card.png", "at": [0, 1] },
                { "kind": "title", "text": "Top", "style": "title", "at": [0, 1] },
                { "kind": "media", "media": "/abs/short.mp4", "at": [0, 4], "in": 2, "out": 5 },
                { "kind": "media", "media": "/abs/short.mp4", "at": [-6, 2], "out": 5 } ] }
            """#)

        // When
        let report = try sut.report(of: value)

        // Then
        #expect(report.clips.map(\.source) == [
            TimelineSource(start: 2, end: 4),
            TimelineSource(start: 1, end: 3),
            TimelineSource(start: 1, end: nil),
            TimelineSource(start: 1, end: 2),
            TimelineSource(start: 1, end: 1.5),
            TimelineSource(start: 1, end: nil),
            TimelineSource(start: 1, end: 2),
            TimelineSource(start: 3, end: 8),
            TimelineSource(start: 2, end: 4),
            TimelineSource(start: 0, end: nil),
            nil,
            nil,
            TimelineSource(start: 2, end: nil),
            TimelineSource(start: 4, end: nil)
        ])
    }

    @Test("a resolved document gives every source from the ranges it pins, and the text writes a media end and no source")
    func reportsResolvedSource() throws {
        // Given
        let value = try Fixture.json(#"""
            { "kind": "sequence",
              "storyline": [
                { "kind": "media", "media": "/abs/short.mp4", "in": 1, "out": 3,
                  "connected": [ { "kind": "media", "media": "/abs/run.mp4", "at": [1.5, 3], "in": 2, "speed": 2 } ] },
                { "kind": "media", "media": "/abs/short.mp4", "in": 2 } ],
              "clips": [ { "kind": "title", "text": "Top", "style": "title", "at": [0, 1] } ] }
            """#)
        let resolved = try ResolvedSequence(plan: Fixture.documentPlanner.plan(value), hashes: FileHashTable())

        // When
        let report = try sut.report(of: value)
        let resolvedReport = sut.report(of: resolved)

        // Then
        let lines = report.text.split(separator: "\n")
        let sources = entries(of: report).map { $0["source"]?.written }
        let resolvedSources = entries(of: resolvedReport).map { $0["source"]?.written }
        #expect(sources == ["[1, 3]", "[2, null]", "[2, 5]", "null"])
        #expect(resolvedSources == ["[1, 3]", "[2, 4]", "[2, 5]", "null"])
        #expect(lines[1].contains("  clip [1, 3)  source [1, 3]  sound -  "))
        #expect(lines[2].contains("  clip [2, 4)  source [2, media end]  sound -  "))
        #expect(lines[4].contains("  visible [0, 1)  source -  sound -  "))
    }

    // MARK: - Private
    private func box(
        _ rect: [Double],
        _ corners: [[Double]]
    ) -> JSONValue {
        .object(JSONObject(members: [
            JSONMember(key: "rect", value: .array(rect.map(JSONValue.number))),
            JSONMember(key: "quad", value: quad(corners))
        ]))
    }

    // Motion data on `/abs/footage.mp4`, its reference frame at media second 0, with a sample every tenth of a second to 2
    // on which the thing at `position` has moved by 50 across and 20 down a second.
    private func movingMotion(from position: Point) -> String {
        (0...20).map { index in
            let time = Double(index) / 10
            return ClipMotionSample(time: time, position: Point(x: position.x + 50 * time, y: position.y + 20 * time))
        }
        .motionData(time: 0)
    }

    private func quad(_ corners: [[Double]]) -> JSONValue {
        .array(corners.map { .array($0.map(JSONValue.number)) })
    }

    private func entries(of nested: JSONValue) -> [JSONObject] {
        let output = nested.objectValue
        return ["storyline", "clips"].flatMap { output?[$0]?.arrayValue?.compactMap(\.objectValue) ?? [] }
    }

    // Every entry of a report's machine output, storyline first.
    private func entries(of report: TimelineReport) -> [JSONObject] {
        let output = report.machineOutput.objectValue
        return ["storyline", "clips"].flatMap { output?[$0]?.arrayValue?.compactMap(\.objectValue) ?? [] }
    }

    // A report's machine output without `instant`, `clock` and `motion`, which a resolved document gives as it keeps
    // them, every instant in sequence time and every motion as resolve pinned it, and without the keys `dropping` names.
    private func withoutClocks(
        _ value: JSONValue,
        dropping keys: [String] = []
    ) -> JSONValue {
        switch value {
        case let .object(object):
            .object(JSONObject(members: object.members.filter { !(["instant", "clock", "motion"] + keys).contains($0.key) }.map { member in
                JSONMember(key: member.key, value: withoutClocks(member.value, dropping: keys))
            }))

        case let .array(elements):
            .array(elements.map { withoutClocks($0, dropping: keys) })

        default:
            value
        }
    }

    // `/abs/leak.mov` has frames every half second to 1.5, and `/abs/short.mp4` every second to 3. The first clip plays
    // from media second 0.5 at speed 2 over [0, 0.5), and the second is remapped from 3 down to 1 over [0.5, 2.5),
    // with a looping clip over [1, 2.5) and one over [1, 1.5) from media second 0.5.
    private var timeMapped: String {
        #"""
        { "kind": "sequence", "format": { "size": [1080, 1920] },
          "storyline": [
            { "kind": "media", "media": "/abs/leak.mov", "in": 0.5, "out": 1.5, "speed": 2 },
            { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 2, "keyframes": [ { "at": 0, "timeRemap": 3 }, { "at": 2, "timeRemap": 1 } ],
              "connected": [ { "kind": "media", "media": "/abs/leak.mov", "at": [0.5, 2], "in": 0.5, "out": 1.5, "loop": true },
                             { "kind": "media", "media": "/abs/leak.mov", "at": [0.5, 1], "in": 0.5 } ] } ] }
        """#
    }

    // A box on [100, 100, 200, 40] with its motion from the frame its instant shows, and a title over the whole sequence.
    private var withMotion: String {
        let motion = writer.data(Quad(Rectangle(x: 100, y: 100, width: 200, height: 40)), in: "/abs/footage.mp4", atMediaTime: 1.5)
        return #"""
            { "kind": "sequence", "theme": { "baseWidth": 1440 },
              "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3,
                "connected": [ { "kind": "rect", "stroke": { "width": 8 }, "area": [100, 100, 200, 40], "parent": "footage", "at": [1.5, 3], "motion": \#(motion) } ] } ],
              "clips": [ { "at": [0, 2], "kind": "title", "text": "Pay now", "style": "title" } ] }
            """#
    }

    // `/abs/footage.mp4` plays media [1, 3) over [0, 2), so sequence time t shows media time t + 1. The null `carrier`
    // has a span of its motion over the frames from media second 1 to 1.5 and one from 1.9 to 2.5, so it is left out
    // over [0.6, 0.9) and visible until 1.6. `box` is parented to it over [0.7, 1.8), and `leaf` over the same window
    // to `middle`, a null without motion parented to it over [0, 1).
    private var withHeldChain: String {
        let motion = [10...15, 19...25].map { frames in
            frames.map { frame in ClipMotionSample(time: Double(frame) / 10, position: Point(x: 200, y: 120)) }
        }
        .motionData(time: 1.5)

        return #"""
            { "kind": "sequence", "storyline": [ { "id": "footage", "kind": "media", "media": "/abs/footage.mp4", "in": 1, "out": 3,
                "connected": [ { "id": "carrier", "at": [1, 3], "kind": "null", "parent": "footage", "area": [100, 100, 200, 40], "motion": \#(motion) },
                               { "id": "box", "at": [1.7, 2.8], "kind": "rect", "fill": "#FFFFFF", "parent": "carrier", "area": [110, 110, 20, 10] },
                               { "id": "middle", "at": [1, 2], "kind": "null", "parent": "carrier", "area": [0, 0, 10, 10] },
                               { "id": "leaf", "at": [1.7, 2.8], "kind": "rect", "fill": "#FFFFFF", "parent": "middle", "area": [0, 0, 10, 10] } ] } ] }
            """#
    }
}
