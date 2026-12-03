//
//  DisplayListTests.swift
//  FramesTests
//
//  Created by JSilver on 11/30/26.
//

import Testing

@testable import Frames

@Suite("DisplayList Tests")
struct DisplayListTests {
    // MARK: - Property
    private static let size = Size(width: 1920, height: 1080)
    private static let frame = Rectangle(x: 0, y: 0, width: 1920, height: 1080)
    private static let background = Color(written: "#000000")
    private static let grain = [FilterEntry(operations: [.grain(amount: 0.2, size: 2)])]

    private static let path = DisplayItem(content: .path(PathItem(filling: frame, color: Color(written: "#FFFFFF"))))
    private static let adjust = DisplayItem(content: .adjust(AdjustItem(filter: grain)))

    // MARK: - Initializer
    // MARK: - Test
    @Test("a list whose items hold no grain is the same list under every seed")
    func dropsSeedWithoutGrain() {
        // Given
        let items = [Self.path, Self.picture(of: Self.list(seed: 3, items: [Self.path]))]

        // When
        let sut = Self.list(seed: 7, items: items)

        // Then
        #expect(sut.seed == 0)
        #expect(sut == Self.list(seed: 8, items: items))
    }

    @Test("a list keeps its seed where a picture's filter or an adjustment holds a grain")
    func keepsSeedWithGrain() {
        // Given
        let nested = Self.list(seed: 7, items: [Self.path])
        let contents = [[Self.adjust], [Self.picture(of: nested, filter: Self.grain)]]

        for items in contents {
            // When
            let sut = Self.list(seed: 7, items: items)

            // Then
            #expect(sut.seed == 7)
            #expect(sut != Self.list(seed: 8, items: items))
        }
    }

    @Test("a grain in a nested list leaves the seed with that list")
    func leavesSeedWithNestedList() {
        // Given
        let nested = Self.list(seed: 7, items: [Self.adjust])
        let matte = ItemTrackMatte(source: nested, mode: .alpha, isInverted: false)
        let items = [Self.picture(of: nested), DisplayItem(trackMatte: matte, content: Self.path.content)]

        // When
        let sut = Self.list(seed: 7, items: items)

        // Then
        #expect(sut.seed == 0)
        #expect(nested.seed == 7)
    }

    @Test("a list of samples keeps its seed where a sample holds a grain")
    func keepsSeedWithGrainInSample() {
        // Given
        let samples = [[Self.path], [Self.path, Self.adjust]]

        // When
        let sut = DisplayList(size: Self.size, background: Self.background, seed: 7, samples: samples)

        // Then
        #expect(sut.seed == 7)
    }

    // MARK: - Private
    private static func list(
        seed: Int,
        items: [DisplayItem]
    ) -> DisplayList {
        DisplayList(size: size, background: background, seed: seed, items: items)
    }

    private static func picture(
        of list: DisplayList,
        filter: [FilterEntry] = []
    ) -> DisplayItem {
        DisplayItem(content: .picture(PictureItem(
            source: .displayList(list),
            rectangle: nil,
            destination: frame,
            filter: filter
        )))
    }
}
