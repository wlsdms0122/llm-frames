//
//  PictureReadAhead.swift
//  Tracking
//
//  Created by JSilver on 11/29/26.
//

// The `count` pictures of a walk read ahead of the tracker, at most `capacity` of them held unread, so the walk's
// stream is read while the tracker works on the pictures before. Let go of, it ends the reading and lets go of the
// walk before it returns.
final class PictureReadAhead: PictureWalk {
    // MARK: - Property
    private let queue: PictureQueue

    // MARK: - Initializer
    init(
        walk: any PictureWalk,
        count: Int,
        capacity: Int
    ) {
        self.queue = PictureQueue(walk: walk, count: count, capacity: capacity)
    }

    deinit {
        queue.stop()
    }

    // MARK: - Public
    func next() throws -> GreyImage {
        try queue.take()
    }

    // MARK: - Private
}
