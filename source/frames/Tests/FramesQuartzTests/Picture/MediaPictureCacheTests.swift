//
//  MediaPictureCacheTests.swift
//  FramesQuartzTests
//
//  Created by JSilver on 11/26/26.
//

import Foundation
import Frames
@testable import FramesQuartz
import Testing

// A renderer keeps the media pictures of the frame it drew last for the next frame, and lets go of every other, so
// the pictures it holds are bounded by what one frame shows, however many files a sequence shows in turn, and the run's
// budget counts them within the floor the renderer's check of each list gives (FRAMES-30 The budget).
@Suite("MediaPictureCache Tests")
struct MediaPictureCacheTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("a frame's picture the frame drawn last used is read once, and one it did not use is read again")
    func keepsPicturesOfFrameDrawnLast() throws {
        // Given
        let decoder = ReadingDecoder()
        let sut = QuartzRenderer(decoder: decoder)
        let first = item(showing: "/cache/first.mov")
        let second = item(showing: "/cache/second.mov")

        // When
        _ = try sut.frame(of: list(of: [first, second]))
        _ = try sut.frame(of: list(of: [first]))
        _ = try sut.frame(of: list(of: [first, second]))

        // Then
        #expect(decoder.readings(of: "/cache/first.mov").count == 1)
        #expect(decoder.readings(of: "/cache/second.mov").count == 2)
    }

    @Test("files shown one after another and then again are read again, since none is kept past the frame after it")
    func keepsNoFileShownBefore() throws {
        // Given
        let decoder = ReadingDecoder()
        let sut = QuartzRenderer(decoder: decoder)
        let paths = (0..<8).map { "/cache/\($0).mov" }

        // When
        for path in paths {
            _ = try sut.frame(of: list(of: [item(showing: path)]))
            _ = try sut.frame(of: list(of: [item(showing: path)]))
        }
        for path in paths {
            _ = try sut.frame(of: list(of: [item(showing: path)]))
        }

        // Then
        #expect(paths.map { decoder.readings(of: $0).count } == Array(repeating: 2, count: paths.count))
    }

    @Test("checking a list raises the budget's pictures floor to twice the pictures of pixels it reads, each once")
    func reservesPicturesOfList() throws {
        // Given
        let budget = MemoryBudget(limit: .unlimited)
        let sut = QuartzRenderer(decoder: ReadingDecoder(), budget: budget)
        let first = item(showing: "/cache/first.mov")
        let page = MediaFrame(
            media: PinnedMedia(source: .page(PinnedFile(path: "/cache/page.pdf", sha256: ""), page: 1)),
            index: 0,
            play: .file
        )
        let pageItem = DisplayItem(
            content: .picture(
                PictureItem(source: .media(.frame(page)), rectangle: nil, destination: Rectangle(x: 0, y: 0, width: 2, height: 2))
            )
        )

        // When
        try sut.check(list(of: [first, item(showing: "/cache/second.mov"), first, pageItem]))

        // Then
        let pictures = try #require(budget.usage.holders.first { $0.holder == .pictures })
        #expect(pictures.floor == 2 * 2 * 32)
    }

    @Test("the pictures kept over frames whose lists were checked are counted within the floor their checks give")
    func countsPicturesWithinFloor() throws {
        // Given
        let budget = MemoryBudget(limit: .unlimited)
        let sut = QuartzRenderer(decoder: ReadingDecoder(), budget: budget)
        let lists = [
            list(of: [item(showing: "/cache/a.mov"), item(showing: "/cache/b.mov")]),
            list(of: [item(showing: "/cache/c.mov"), item(showing: "/cache/d.mov")]),
            list(of: [item(showing: "/cache/a.mov")])
        ]
        for list in lists {
            try sut.check(list)
        }

        // When
        for list in lists {
            _ = try sut.frame(of: list)
        }

        // Then
        let pictures = try #require(budget.usage.holders.first { $0.holder == .pictures })
        #expect(pictures.floor == 2 * 2 * 32)
        #expect(pictures.peak == pictures.floor)
    }

    @Test("a frame two plays of one file show is read once, and a list's check counts its picture once")
    func readsFrameOfTwoPlaysOnce() throws {
        // Given
        let budget = MemoryBudget(limit: .unlimited)
        let decoder = ReadingDecoder()
        let sut = QuartzRenderer(decoder: decoder, budget: budget)
        let tiles = list(of: [
            item(showing: "/cache/tile.mov", play: .place("clips[0]")),
            item(showing: "/cache/tile.mov", play: .place("clips[1]"))
        ])

        // When
        try sut.check(tiles)
        _ = try sut.frame(of: tiles)

        // Then
        #expect(decoder.readings(of: "/cache/tile.mov").count == 1)
        let pictures = try #require(budget.usage.holders.first { $0.holder == .pictures })
        #expect(pictures.floor == 2 * 32)
    }

    @Test("each frame drawn gives the decoder the plays it showed, those drawn from a picture kept for another play among them")
    func givesShownPlays() throws {
        // Given
        let decoder = ReadingDecoder()
        let sut = QuartzRenderer(decoder: decoder)
        let first = item(showing: "/cache/tile.mov", play: .place("clips[0]"))
        let second = item(showing: "/cache/tile.mov", play: .place("clips[1]"))

        // When
        _ = try sut.frame(of: list(of: [first, second]))
        _ = try sut.frame(of: list(of: [second]))
        _ = try sut.frame(of: list(of: []))

        // Then
        #expect(decoder.plays == [.place("clips[0]")])
        #expect(decoder.frames.map { $0.map(\.play) } == [[.place("clips[0]"), .place("clips[1]")], [.place("clips[1]")], []])
    }

    @Test("the metal renderer gives the decoder the plays each frame it drew showed, a frame it read twice among them")
    func givesShownPlaysFromMetal() throws {
        // Given
        let decoder = ReadingDecoder()
        let sut = MetalRenderer(decoder: decoder)
        let first = item(showing: "/cache/tile.mov", play: .place("clips[0]"))

        // When
        _ = try sut.frame(of: list(of: [first]))
        _ = try sut.frame(of: list(of: []))

        // Then
        #expect(decoder.frames.map { Set($0.map(\.play)) } == [[.place("clips[0]")], []])
    }

    @Test(
        "a frame drawn before another tells the decoder, once it has read its own pictures, the next list's frames it does not read",
        arguments: [false, true]
    )
    func tellsNextFrames(isMetal: Bool) throws {
        // Given
        let decoder = ReadingDecoder()
        let sut: any Renderer = isMetal ? MetalRenderer(decoder: decoder) : QuartzRenderer(decoder: decoder)
        let first = MediaPlay.place("clips[0]")
        let second = MediaPlay.place("clips[1]")
        let current = list(of: [item(showing: "/cache/a.mov", play: first), item(showing: "/cache/b.mov", play: second)])
        let next = list(of: [
            item(showing: "/cache/a.mov", play: first, index: 2),
            item(showing: "/cache/b.mov", play: second),
            item(showing: "/cache/a.mov", play: first, index: 3)
        ])

        // When
        _ = try sut.frame(of: current, upcoming: [next])
        _ = try sut.frame(of: next, upcoming: [])

        // Then
        #expect(decoder.told == [ReadingDecoder.Telling(path: "/cache/a.mov", indices: [2, 3], play: first, asked: 2)])
        #expect(decoder.plays == [first, second, first, first])
    }

    @Test(
        "a frame tells the decoder, before it reads its own pictures, the frames each play asks over the lists drawn after it, in the order they ask them",
        arguments: [false, true]
    )
    func tellsUpcomingFrames(isMetal: Bool) throws {
        // Given
        let decoder = ReadingDecoder()
        let sut: any Renderer = isMetal ? MetalRenderer(decoder: decoder) : QuartzRenderer(decoder: decoder)
        let first = MediaPlay.place("clips[0]")
        let second = MediaPlay.place("clips[1]")
        let current = list(of: [item(showing: "/cache/a.mov", play: first)])
        let next = list(of: [item(showing: "/cache/a.mov", play: first, index: 2)])
        let last = list(of: [
            item(showing: "/cache/b.mov", play: second, index: 7),
            item(showing: "/cache/a.mov", play: first, index: 5)
        ])

        // When
        _ = try sut.frame(of: current, upcoming: [next, last])
        _ = try sut.frame(of: next, upcoming: [last])
        _ = try sut.frame(of: last, upcoming: [])

        // Then
        #expect(decoder.expected == [
            ReadingDecoder.Expectation(path: "/cache/a.mov", indices: [2, 5], play: first, asked: 0),
            ReadingDecoder.Expectation(path: "/cache/b.mov", indices: [7], play: second, asked: 0),
            ReadingDecoder.Expectation(path: "/cache/b.mov", indices: [7], play: second, asked: 1),
            ReadingDecoder.Expectation(path: "/cache/a.mov", indices: [5], play: first, asked: 1)
        ])
        #expect(decoder.told.map(\.indices) == [[2], [7], [5]])
    }

    @Test(
        "a mixed picture's two frames are read in its play frame i first, told for the next frame in that order and given back once the frame is drawn",
        arguments: [false, true]
    )
    func readsBothFramesOfMixedPicture(isMetal: Bool) throws {
        // Given
        let decoder = ReadingDecoder()
        let sut: any Renderer = isMetal ? MetalRenderer(decoder: decoder) : QuartzRenderer(decoder: decoder)
        let play = MediaPlay.place("clips[0]")
        let current = list(of: [try mixedItem(showing: "/cache/slow.mov", play: play, index: 0, weight: 0.25)])
        let next = list(of: [try mixedItem(showing: "/cache/slow.mov", play: play, index: 2, weight: 0.5)])

        // When
        _ = try sut.frame(of: current, upcoming: [next])
        _ = try sut.frame(of: next, upcoming: [])

        // Then
        #expect(decoder.indices(of: "/cache/slow.mov") == [0, 1, 2, 3])
        #expect(decoder.plays == [play, play, play, play])
        #expect(decoder.told == [ReadingDecoder.Telling(path: "/cache/slow.mov", indices: [2, 3], play: play, asked: 2)])
        #expect(decoder.frames.map { $0.map(\.picture) } == [[.frame(0), .frame(1)], [.frame(2), .frame(3)]])
    }

    @Test("a mixed picture's two frames are both counted in the budget's pictures floor and hold, and the mixed picture is not")
    func countsBothFramesOfMixedPicture() throws {
        // Given
        let budget = MemoryBudget(limit: .unlimited)
        let sut = QuartzRenderer(decoder: ReadingDecoder(), budget: budget)
        let lists = [
            list(of: [try mixedItem(showing: "/cache/slow.mov", index: 0, weight: 0.25)]),
            list(of: [try mixedItem(showing: "/cache/slow.mov", index: 2, weight: 0.5)])
        ]
        for list in lists {
            try sut.check(list)
        }

        // When
        for list in lists {
            _ = try sut.frame(of: list)
        }

        // Then
        // Each list reads two 2 by 2 pictures of working values at 8 bytes a pixel, and the floor is twice that.
        let pictures = try #require(budget.usage.holders.first { $0.holder == .pictures })
        #expect(pictures.floor == 2 * 2 * 32)
        #expect(pictures.peak == pictures.floor)
    }

    // MARK: - Private
    // A picture item of frame `index` of the video at `path` in `play`, filling a 2 by 2 list.
    private func item(
        showing path: String,
        play: MediaPlay = .file,
        index: Int = 0
    ) -> DisplayItem {
        picture(of: .frame(frame(of: path, play: play, index: index)))
    }

    // A picture item of frame `index` of the video at `path` in `play` mixed with the frame after it at `weight`,
    // filling a 2 by 2 list.
    private func mixedItem(
        showing path: String,
        play: MediaPlay = .file,
        index: Int,
        weight: Double
    ) throws -> DisplayItem {
        let blend = try #require(FrameBlend(weight: weight))
        let mixed = try #require(MixedPicture(frame: frame(of: path, play: play, index: index), blend: blend))

        return picture(of: .mixed(mixed))
    }

    private func frame(
        of path: String,
        play: MediaPlay,
        index: Int
    ) -> MediaFrame {
        MediaFrame(
            media: PinnedMedia(source: .file(PinnedFile(path: path, sha256: ""), frameTimes: [0, 1, 2, 3])),
            index: index,
            play: play
        )
    }

    private func picture(of source: SourcePicture) -> DisplayItem {
        let picture = PictureItem(
            source: .media(source),
            rectangle: nil,
            destination: Rectangle(x: 0, y: 0, width: 2, height: 2)
        )

        return DisplayItem(content: .picture(picture))
    }

    private func list(of items: [DisplayItem]) -> DisplayList {
        DisplayList(size: Size(width: 2, height: 2), background: Color(written: "#000000"), seed: 0, items: items)
    }
}
