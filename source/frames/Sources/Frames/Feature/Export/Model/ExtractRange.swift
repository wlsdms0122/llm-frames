//
//  ExtractRange.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// The frames `extract` writes, as `--from`, `--to` and `--step` give them (FRAMES-23). `whole` is none of them given:
// the one frame of a still and a page, and over anything else the frames from 0 to the end at a step of a second.
// `written` is any of them given, each bound nil where its option is not and the step a second where `--step` is not,
// which a still and a page refuse, since they have one frame at time 0.
package enum ExtractRange: Equatable, Sendable {
    case whole
    case written(from: Double?, to: Double?, step: ExtractStep)

    // MARK: - Property
    // The step of a range whose `--step` is not given.
    package static let defaultStep = ExtractStep.seconds(1)

    // The range's bounds and its step, the whole of the media or sequence at the default step for `whole`.
    var bounds: (from: Double?, to: Double?, step: ExtractStep) {
        switch self {
        case .whole:
            (nil, nil, Self.defaultStep)

        case let .written(from, to, step):
            (from, to, step)
        }
    }

    // MARK: - Initializer
    // The range the options give, `whole` where none of them is given.
    package init(
        from: Double?,
        to: Double?,
        step: ExtractStep?
    ) {
        guard from != nil || to != nil || step != nil else {
            self = .whole
            return
        }

        self = .written(from: from, to: to, step: step ?? Self.defaultStep)
    }

    // MARK: - Public
    // MARK: - Private
}
