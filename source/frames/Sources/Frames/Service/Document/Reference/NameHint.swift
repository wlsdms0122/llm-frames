//
//  NameHint.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// What a message adds to a name that finds nothing of its kind (FRAMES-17 Packs): what the name's pack holds of the
// kind and the other kinds it holds the name as, the packs there are where its pack is not one of them, or for a name
// of another spelling the nearest name of the kind the pack `frames` holds.
package enum NameHint: Equatable, Sendable {
    // The name is `<pack>/<name>` and its pack is there, holding `names`; `nearest` is the one near the name, where one
    // is, and `roles` the other kinds the pack holds the name as, in the order of `ReferenceKind.allCases`, empty where
    // it holds it as none.
    case pack(pack: String, names: [String], nearest: String?, roles: [ReferenceKind])
    // The name is `<pack>/<name>` and no pack has that name; `packs` are the packs there are, and `nearest` the one near
    // `pack`, where one is.
    case unknownPack(pack: String, packs: [String], nearest: String?)
    // The name is not `<pack>/<name>`, or is an absolute path where the kind takes none; `nearest` is the name the
    // pack `frames` holds that is near it, where one is.
    case spelling(nearest: String?)

    // MARK: - Property
    // The pack that ships with frames.
    static let shippedPack = "frames"
    // The fewest characters a prefix has for a name to be near another by it, so a name of one or two letters, which
    // begins many names, is near none by that alone.
    static let shortestPrefix = 3

    // MARK: - Initializer
    // `name` finds nothing of `kind`. `packs` gives the names of the packs there are, and `names` the names a pack
    // holds of a kind, as `<pack>/<name>`, or nil where no pack has that name.
    package init(
        name: String,
        kind: ReferenceKind,
        packs: () throws -> [String],
        names: (ReferenceKind, String) throws -> [String]?
    ) rethrows {
        switch PackReference(name) {
        case let .pack(pack, written):
            guard let held = try names(kind, pack) else {
                let there = try packs()
                self = .unknownPack(pack: pack, packs: there, nearest: Self.nearest(to: pack, among: there))
                return
            }

            let roles = try ReferenceKind.allCases.filter { role in
                try role != kind && names(role, pack)?.contains(name) == true
            }
            self = .pack(pack: pack, names: held, nearest: Self.nearest(to: written, among: held), roles: roles)

        case .path, nil:
            self = .spelling(nearest: Self.nearest(to: name, among: try names(kind, Self.shippedPack) ?? []))
        }
    }

    // MARK: - Public
    // The sentences after the message's first, each led by ". ", for `name`. `things` names what the kind is more than
    // one of, as `head presets`, and `rule` is how a name of the kind is spelled.
    func text(
        name: String,
        things: String,
        rule: String
    ) -> String {
        switch self {
        case let .pack(pack, names, nearest, roles):
            let held = names.isEmpty
                ? "The pack \(quoted(pack)) holds no \(things)"
                : "The pack \(quoted(pack)) holds the \(things) \(names.joined(separator: ", "))"
            return ". " + role(of: name, in: pack, roles: roles) + (nearest.map { "Did you mean \(quoted($0))? " } ?? "")
                + held

        case let .unknownPack(pack, packs, nearest):
            let there = packs.isEmpty
                ? "There is no pack \(quoted(pack)), and there are no packs"
                : "There is no pack \(quoted(pack)), and the packs are \(packs.joined(separator: ", "))"
            return ". " + (nearest.map { "Did you mean the pack \(quoted($0))? " } ?? "") + there

        case let .spelling(nearest):
            return ". " + (nearest.map { "Did you mean \(quoted($0))? " } ?? "") + rule
        }
    }

    // The first of `names` whose last part, its `<name>` or the whole of a pack's name, is nearest `written`, where
    // one is near.
    package static func nearest(
        to written: String,
        among names: [String]
    ) -> String? {
        nearest(to: written, among: names) { String($0.split(separator: "/").last ?? "") }
    }

    // The hint a stop on a name looked up in a set known where it stands ends with, `. Did you mean "<name>"?`, the
    // first in name order of `names` whose whole name is nearest `written`, or nothing where none is near.
    package static func suggestion(
        for written: String,
        among names: [String]
    ) -> String {
        guard let near = nearest(to: written, among: names.sorted(), part: { $0 }) else { return "" }

        return ". Did you mean \(JSONValue.string(near).written)?"
    }

    // MARK: - Private
    // The sentence that names the other kinds the pack holds `name` as and how each is written, followed by ". ", or
    // nothing where it holds it as none.
    private func role(
        of name: String,
        in pack: String,
        roles: [ReferenceKind]
    ) -> String {
        guard let first = roles.first else { return "" }

        let others = roles.dropFirst().map { ", and \($0.singular), written \($0.form(of: name))" }
        return "\(quoted(name)) is \(first.singular) of the pack \(quoted(pack)), written \(first.form(of: name))"
            + others.joined() + ". "
    }

    // The first of `names` whose `part` is nearest `written`, where one is near, by the least edit distance. The
    // distance is between what the two write after the last "/" they share before it, so two names of one pack are as
    // far apart as their names are. A part is near at an edit distance of at most 1, or a third of the longer of the
    // two where that is more, that is under half the characters of the longer, and also where `written` begins it and
    // begins no other part, or it begins `written` and no other part does, that prefix being `shortestPrefix`
    // characters or more.
    private static func nearest(
        to written: String,
        among names: [String],
        part: (String) -> String
    ) -> String? {
        let parts = names.map(part)
        let begun = parts.filter { $0 != written && $0.count >= shortestPrefix && written.hasPrefix($0) }
        let beginning = written.count >= shortestPrefix ? parts.filter { $0 != written && $0.hasPrefix(written) } : []
        let byPrefix = Set([begun, beginning].filter { $0.count == 1 }.joined())
        let scored = zip(names, parts).map { name, part in
            let (ownWritten, ownPart) = afterSharedPack(written, part)
            let allowed = max(1, max(ownWritten.count, ownPart.count) / 3)
            let distance = editDistance(ownWritten, ownPart)
            let isWithin = distance <= allowed && distance * 2 < max(ownWritten.count, ownPart.count)
            return (name: name, distance: distance, isNear: isWithin || byPrefix.contains(part))
        }
        let near = scored.filter(\.isNear)
        guard let least = near.map(\.distance).min() else { return nil }

        return near.first { $0.distance == least }?.name
    }

    // What each of two names writes after the last "/" that ends a beginning they share, the whole of each where they
    // share none.
    private static func afterSharedPack(
        _ first: String,
        _ second: String
    ) -> (first: [Character], second: [Character]) {
        let shared = zip(first, second).prefix { $0 == $1 }.map(\.0)
        let count = shared.lastIndex(of: "/").map { $0 + 1 } ?? 0

        return (Array(first.dropFirst(count)), Array(second.dropFirst(count)))
    }

    // The fewest characters inserted, deleted or replaced, or pairs of neighbouring characters swapped, to turn
    // `source` into `target`, each character taking part in at most one swap.
    private static func editDistance(
        _ source: [Character],
        _ target: [Character]
    ) -> Int {
        var beforePrevious = [Int]()
        var previous = Array(0...target.count)
        for (sourceIndex, sourceCharacter) in source.enumerated() {
            var current = [sourceIndex + 1]
            for (targetIndex, targetCharacter) in target.enumerated() {
                let replaced = previous[targetIndex] + (sourceCharacter == targetCharacter ? 0 : 1)
                var least = min(replaced, previous[targetIndex + 1] + 1, current[targetIndex] + 1)
                if
                    sourceIndex > 0,
                    targetIndex > 0,
                    sourceCharacter == target[targetIndex - 1],
                    source[sourceIndex - 1] == targetCharacter
                {
                    least = min(least, beforePrevious[targetIndex - 1] + 1)
                }
                current.append(least)
            }
            beforePrevious = previous
            previous = current
        }

        return previous[target.count]
    }

    private func quoted(_ string: String) -> String {
        JSONValue.string(string).written
    }
}
