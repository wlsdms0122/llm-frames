//
//  DisplayListError.swift
//  Frames
//
//  Created by JSilver on 11/17/26.
//

enum DisplayListError: Error, Equatable, CustomStringConvertible, Sendable {
    case unreadableVersion(place: Place, kind: String, written: String, current: String)
    case differentSeed(place: Place, kind: String, seed: Int, listSeed: Int)
    case frameOutOfRange(place: Place, kind: String, frame: Int, count: Int)
    case frameOfPage(place: Place, kind: String, written: String)
    case trackMatteSize(place: Place, kind: String, size: Size, listSize: Size)
    case differentSample(place: Place, kind: String)
    case frameBlendWeight(place: Place, kind: String, written: String)
    case frameBlendPastMedia(place: Place, kind: String)

    // MARK: - Property
    var description: String {
        switch self {
        case let .unreadableVersion(place, kind, written, current):
            "\(place) (\(kind)): the display list was written by frames \(quoted(written)), and frames \(current) reads "
                + "only one written by frames \(current.split(separator: ".").prefix(1).joined()).0 up to "
                + "\(current.split(separator: ".").prefix(2).joined(separator: "."))"

        case let .differentSeed(place, kind, seed, listSeed):
            "\(place) (\(kind)): seed \(seed) differs from \(listSeed), the seed of the first grain in the list, and "
                + "every grain of an output frame takes that frame's number"

        case let .frameOutOfRange(place, kind, frame, count):
            "\(place) (\(kind)): frame \(frame) is not a frame of the media, whose frames are 0 to \(count - 1)"

        case let .frameOfPage(place, kind, written):
            "\(place) (\(kind)): frame \(written) is given for a page of a PDF, which is read by region and scale, "
                + "so its frame is null"

        case let .trackMatteSize(place, kind, size, listSize):
            "\(place) (\(kind)): the track matte's source is \(written(size)), and a track matte's source is the size "
                + "of the list that holds its item, \(written(listSize))"

        case let .differentSample(place, kind):
            "\(place) (\(kind)): differs from the first sample list, and the sample lists of a frame hold the same items in "
                + "the same order and differ only in the fields that move"

        case let .frameBlendWeight(place, kind, written):
            "\(place) (\(kind)): frame blend \(written) is no weight above 0 and below 1, and a source that shows its "
                + "frame alone writes null"

        case let .frameBlendPastMedia(place, kind):
            "\(place) (\(kind)): a frame blend mixes in the frame after the source's frame, which its media does not "
                + "hold"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
    private func quoted(_ string: String) -> String {
        JSONValue.string(string).written
    }

    private func written(_ size: Size) -> String {
        "\(JSONValue.number(size.width).written) by \(JSONValue.number(size.height).written)"
    }
}
