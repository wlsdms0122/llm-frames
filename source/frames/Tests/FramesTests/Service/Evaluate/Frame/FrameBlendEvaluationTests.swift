//
//  FrameBlendEvaluationTests.swift
//  FramesTests
//
//  Created by JSilver on 11/29/26.
//

import Testing

@testable import Frames

@Suite("FrameBlendEvaluation Tests")
struct FrameBlendEvaluationTests {
    // MARK: - Property
    private let sut = Evaluator()

    // MARK: - Initializer
    // MARK: - Test
    @Test("a slowed clip with frameBlending gives its source the weight of the next frame, and one without it none")
    func givesWeight() throws {
        // Given
        // `/abs/footage.mp4` has a frame every 0.1 seconds. At 0.1 a clip at speed 0.5 shows media time 0.05.
        let blended = try resolved(storyline(frameBlending: true))
        let unblended = try resolved(storyline(frameBlending: false))

        // When
        let frames = sourcePictures(in: sut.displayList(of: blended, at: 0.1))
        let unblendedFrames = sourcePictures(in: sut.displayList(of: unblended, at: 0.1))
        let onTimestamp = sourcePictures(in: sut.displayList(of: blended, at: 0.2))

        // Then
        #expect(frames.map(\.frame.picture) == [.frame(0)])
        #expect(frames.map(weight(of:)) == [0.5])
        #expect(unblendedFrames.map(\.frame.picture) == [.frame(0)])
        #expect(unblendedFrames.map(weight(of:)) == [nil])
        #expect(onTimestamp.map(\.frame.picture) == [.frame(1)])
        #expect(onTimestamp.map(weight(of:)) == [nil])
    }

    @Test("a connected clip with frameBlending gives its source the weight, and holds past out at its last frame alone")
    func holdsPastOutAlone() throws {
        // Given
        let document = ##"""
            { "kind": "sequence", "format": { "size": [1920, 1080] }, "storyline": [ { "kind": "solid", "color": "#000000", "duration": 4, "connected": [
              { "at": [0, 2], "kind": "media", "media": "/abs/footage.mp4", "in": 0, "out": 0.25, "speed": 0.5, "frameBlending": true }
            ] } ] }
            """##
        let sequence = try resolved(document)

        // When
        let playing = sourcePictures(in: sut.displayList(of: sequence, at: 0.1))
        let held = sourcePictures(in: sut.displayList(of: sequence, at: 1.5))

        // Then
        #expect(playing.map(\.frame.picture) == [.frame(0)])
        #expect(playing.map(weight(of:)) == [0.5])
        #expect(held.map(\.frame.picture) == [.frame(2)])
        #expect(held.map(weight(of:)) == [nil])
    }

    @Test("a clip with motion blur and frameBlending carries one weight in every sample list, which reads back")
    func carriesWeightInEverySample() throws {
        // Given
        let document = ##"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "media": "/abs/footage.mp4", "in": 0, "out": 4, "speed": 0.5,
              "frameBlending": true, "motionBlur": true,
              "keyframes": [ { "at": 0, "position": [0, 540] }, { "at": 8, "position": [1920, 540] } ] } ] }
            """##
        let sequence = try resolved(document)

        // When
        let list = sut.displayList(of: sequence, at: 0.1)
        // A list with no grain reads back with seed 0, so it is compared by the bytes it writes.
        let written = DisplayListWriter().write(list)
        let read = try DisplayListReader().read(written)

        // Then
        guard case let .samples(samples) = list.content else {
            Issue.record("the frame has no samples")
            return
        }
        let blends = samples.map { sample in
            sourcePictures(in: DisplayList(size: list.size, background: list.background, seed: list.seed, items: sample))
                .map(weight(of:))
        }
        #expect(samples.count > 1)
        #expect(blends.allSatisfy { $0 == [0.5] })
        #expect(DisplayListWriter().write(read) == written)
    }

    @Test("a compound clip takes no frameBlending, and its video with the key mixes at the nested time")
    func mixesInsideCompoundClip() throws {
        // Given
        let document = ##"""
            { "kind": "sequence", "storyline": [ { "kind": "media", "speed": 0.5, "media": { "kind": "sequence", "storyline": [
              { "kind": "media", "media": "/abs/footage.mp4", "in": 0, "out": 4, "frameBlending": true } ] } } ] }
            """##
        let sequence = try resolved(document)

        // When
        let frames = sourcePictures(in: sut.displayList(of: sequence, at: 0.1))

        // Then
        #expect(frames.map(\.frame.picture) == [.frame(0)])
        #expect(frames.map(weight(of:)) == [0.5])
    }

    @Test("a transition's cover and matte at a media time between two frames show the frame alone, between clips with frameBlending")
    func showsCoverAndMatteAlone() throws {
        // Given
        // The cover and the matte are `/abs/leak.mov`, two seconds with a frame every 0.5, so at progress 0.1 they show
        // media time 0.2, between frames 0 and 1.
        let planner = DocumentPlanner(
            mediaFacts: Fixture.mediaFacts,
            presets: PresetTable(
                transitions: [
                    "reveal": TransitionPreset(
                        description: "",
                        seconds: 1,
                        over: .incoming,
                        audio: .constantPower,
                        incoming: Span(ease: .linear, keys: []),
                        outgoing: nil,
                        cover: Cover(source: .media("/abs/leak.mov"), colorSpace: nil, span: Span(ease: .linear, keys: [])),
                        matte: Matte(media: "/abs/leak.mov", colorSpace: nil, softness: 0.1, isInverted: false, ease: .linear)
                    )
                ],
                animations: Fixture.presets.animations,
                filters: [:]
            ),
            shaper: Fixture.shaper,
            library: Fixture.library
        )
        let document = #"""
            { "kind": "sequence", "storyline": [
              { "kind": "media", "media": "/abs/footage.mp4", "in": 0, "out": 3, "frameBlending": true },
              { "kind": "media", "media": "/abs/short.mp4", "in": 0, "out": 3, "frameBlending": true, "transition": "reveal" } ] }
            """#
        let sequence = try ResolvedSequence(plan: planner.plan(Fixture.json(document)), hashes: FileHashTable())
        let transition = try #require(sequence.storyline.entries[1].transition)
        let time = transition.start + 0.1 * (transition.end - transition.start)

        // When
        let list = sut.displayList(of: sequence, at: time)

        // Then
        let pictures = list.items.compactMap { item -> PictureItem? in
            guard case let .picture(picture) = item.content else { return nil }

            return picture
        }
        let covers = pictures.compactMap { picture -> SourcePicture? in
            guard case let .media(source) = picture.source, source.frame.file.path == "/abs/leak.mov" else { return nil }

            return source
        }
        let mattes = pictures.compactMap(\.matte).map(\.frame)
        #expect(pictures.compactMap(\.matte).map { ($0.progress * 1_000_000).rounded() } == [100_000])
        #expect(covers.map(\.frame.picture) == [.frame(0)])
        #expect(covers.map(weight(of:)) == [nil])
        #expect(mattes.map(\.picture) == [.frame(0)])
    }

    // MARK: - Private
    private func storyline(frameBlending: Bool) -> String {
        """
        { "kind": "sequence", "storyline": [
          { "kind": "media", "media": "/abs/footage.mp4", "in": 0, "out": 4, "speed": 0.5, "frameBlending": \(frameBlending) } ] }
        """
    }

    private func resolved(_ document: String) throws -> ResolvedSequence {
        try ResolvedSequence(plan: Fixture.documentPlanner.plan(Fixture.json(document)), hashes: FileHashTable())
    }

    // Every media source's picture the list draws, its nested lists' and its first sample list's included, in order.
    private func sourcePictures(in list: DisplayList) -> [SourcePicture] {
        let items = switch list.content {
        case let .items(items):
            items

        case let .samples(samples):
            samples.first ?? []
        }

        return items.flatMap { item -> [SourcePicture] in
            guard case let .picture(picture) = item.content else { return [] }

            switch picture.source {
            case let .media(source):
                return [source]

            case let .displayList(nested):
                return sourcePictures(in: nested)
            }
        }
    }

    // The weight of frame i + 1 where the picture is the mixed picture of two frames, nil for a frame alone.
    private func weight(of picture: SourcePicture) -> Double? {
        guard case let .mixed(mixed) = picture else { return nil }

        return mixed.blend.weight
    }
}
