//
//  ScriptedTracker.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import Foundation
@testable import Tracking

// A tracker that reports for what it is given the frames `script` gives, and keeps what it was given and from which
// frame, which a test of what wraps a tracker reads. What it keeps is read and written under `lock`.
final class ScriptedTracker: Tracker, @unchecked Sendable {
    // MARK: - Property
    var given: [(quad: Quad, start: Int, range: ClosedRange<Double>)] {
        lock.withLock { calls }
    }

    private let script: @Sendable (Quad) -> [TrackedFrame]
    private let lock = NSLock()
    private var calls: [(quad: Quad, start: Int, range: ClosedRange<Double>)] = []

    // MARK: - Initializer
    init(script: @escaping @Sendable (Quad) -> [TrackedFrame]) {
        self.script = script
    }

    // MARK: - Public
    func track(
        _ target: Quad,
        in source: any PictureSource,
        atFrame start: Int,
        over range: ClosedRange<Double>
    ) throws -> [TrackedFrame] {
        lock.withLock { calls.append((target, start, range)) }

        return script(target)
    }

    // MARK: - Private
}
