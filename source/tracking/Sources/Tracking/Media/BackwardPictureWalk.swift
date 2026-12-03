//
//  BackwardPictureWalk.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

// A walk back from frame `first` to frame `last`, read in ranges, since the picture stream runs forward only. Each
// range is one stream that ends at the frame before the range read last, read whole and given from its last frame
// back. The range after is read ahead while the tracker works on the pictures of this one. The first range is
// `firstRangeLength` frames, each after it twice as long as the one before, up to `largestRangeLength`, so the walk
// holds the pictures of two ranges at most.
final class BackwardPictureWalk: PictureWalk {
    // MARK: - Property
    private let last: Int
    private let largestRangeLength: Int
    // The pictures of the frames from the first index of a range to the last, in time order.
    private let stream: (ClosedRange<Int>) throws -> any PictureWalk

    // The last frame of the next range.
    private var high: Int
    private var rangeLength: Int
    // The pictures of the range read and not yet given, in time order.
    private var pictures: [GreyImage] = []
    // The range after, being read, and the number of its frames.
    private var ahead: (pictures: PictureReadAhead, count: Int)?

    // MARK: - Initializer
    init(
        first: Int,
        last: Int,
        firstRangeLength: Int,
        largestRangeLength: Int,
        stream: @escaping (ClosedRange<Int>) throws -> any PictureWalk
    ) {
        self.last = last
        self.largestRangeLength = largestRangeLength
        self.stream = stream
        self.high = first
        self.rangeLength = firstRangeLength
    }

    // MARK: - Public
    func next() throws -> GreyImage {
        if pictures.isEmpty {
            guard let range = try ahead ?? readAhead() else {
                preconditionFailure("a walk reads no picture past its last frame")
            }
            pictures = try (0..<range.count).map { _ in try range.pictures.next() }
            ahead = try readAhead()
        }

        return pictures.removeLast()
    }

    // MARK: - Private
    // Starts the stream of the next range and its reading, nil past the walk's last frame.
    private func readAhead() throws -> (pictures: PictureReadAhead, count: Int)? {
        guard high >= last else { return nil }
        let range = max(last, high - rangeLength + 1)...high
        high = range.lowerBound - 1
        rangeLength = min(2 * rangeLength, largestRangeLength)

        return (PictureReadAhead(walk: try stream(range), count: range.count, capacity: range.count), range.count)
    }
}
