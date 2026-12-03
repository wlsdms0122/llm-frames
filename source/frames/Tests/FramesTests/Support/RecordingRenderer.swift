//
//  RecordingRenderer.swift
//  FramesTests
//
//  Created by JSilver on 11/17/26.
//

@testable import Frames

// Draws each list as a bitmap carrying its frame number, which it reads from the seed of the first `grain` in the list
// or a list nested in it, so a list with none counts as frame 0. `refusesSamples` refuses a list given as samples, as a
// renderer that cannot draw their mean does.
struct RecordingRenderer: Renderer {
    // MARK: - Property
    let log: RoleCallLog
    let refuses: Bool
    let refusesSamples: Bool

    // MARK: - Initializer
    init(
        log: RoleCallLog,
        refuses: Bool = false,
        refusesSamples: Bool = false
    ) {
        self.log = log
        self.refuses = refuses
        self.refusesSamples = refusesSamples
    }

    // MARK: - Lifecycle
    func check(_ list: DisplayList) throws {
        log.record(.checkList(frame: frame(of: list)))
        guard !refuses, !refusesSamples || list.samples == nil else { throw RoleRefusal.renderer }
    }

    // A list's bitmap carries its frame number and reads no media picture.
    func pictureBytes(of list: DisplayList) throws -> Int {
        0
    }

    func frame(
        of list: DisplayList,
        upcoming: [DisplayList]
    ) throws -> Pixels {
        log.record(.draw(frame: frame(of: list), upcoming: upcoming.map(frame(of:))))

        return .bitmap(Bitmap(frame: frame(of: list)))
    }

    // MARK: - Public
    // MARK: - Private
    private func frame(of list: DisplayList) -> Int {
        guard list.seed == 0 else { return list.seed }

        let items = list.samples?.flatMap { $0 } ?? list.items
        let nested = items.flatMap { item -> [DisplayList] in
            guard case let .picture(picture) = item.content, case let .displayList(source) = picture.source else {
                return [item.trackMatte?.source].compactMap { $0 }
            }

            return [source] + [item.trackMatte?.source].compactMap { $0 }
        }

        return nested.lazy.map(frame(of:)).first { $0 != 0 } ?? 0
    }
}
