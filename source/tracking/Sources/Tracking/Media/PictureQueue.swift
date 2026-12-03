//
//  PictureQueue.swift
//  Tracking
//
//  Created by JSilver on 11/29/26.
//

import Foundation

// The pictures of a walk, read in turn on a thread of its own from when the queue is made and held until they are
// taken, at most `capacity` at a time. The thread is the only reader of the walk and lets go of it where it ends: once
// `count` pictures are read, the walk fails, or the queue is stopped. Its state is read and written under `condition`.
final class PictureQueue: @unchecked Sendable {
    // MARK: - Property
    private let condition = NSCondition()
    private let thread = DispatchGroup()
    private var walk: (any PictureWalk)?
    private var pictures: [GreyImage] = []
    private var failure: (any Error)?
    private var isEnded = false
    private var isStopped = false

    // MARK: - Initializer
    init(
        walk: any PictureWalk,
        count: Int,
        capacity: Int
    ) {
        self.walk = walk
        thread.enter()
        Thread { [self] in
            read(count: count, capacity: capacity)
            self.walk = nil
            thread.leave()
        }.start()
    }

    // MARK: - Public
    // The next picture of the walk, waited for where it is not read yet. A walk that failed throws its error once the
    // pictures read before it are taken.
    func take() throws -> GreyImage {
        condition.lock()
        defer { condition.unlock() }

        while pictures.isEmpty, !isEnded {
            condition.wait()
        }
        guard pictures.isEmpty else {
            let picture = pictures.removeFirst()
            condition.signal()

            return picture
        }
        guard let failure else { preconditionFailure("a walk reads no picture past its last frame") }

        throw failure
    }

    // Ends the reading after the picture being read and waits until the walk is let go of.
    func stop() {
        condition.lock()
        isStopped = true
        condition.broadcast()
        condition.unlock()
        thread.wait()
    }

    // MARK: - Private
    private func read(
        count: Int,
        capacity: Int
    ) {
        for _ in 0..<count {
            condition.lock()
            while pictures.count >= capacity, !isStopped {
                condition.wait()
            }
            let isStopped = isStopped
            condition.unlock()
            if isStopped { break }

            let read = Result { try walk!.next() }
            condition.lock()
            switch read {
            case let .success(picture):
                pictures.append(picture)

            case let .failure(error):
                failure = error
            }
            condition.signal()
            condition.unlock()
            if failure != nil { break }
        }

        condition.lock()
        isEnded = true
        condition.broadcast()
        condition.unlock()
    }
}
