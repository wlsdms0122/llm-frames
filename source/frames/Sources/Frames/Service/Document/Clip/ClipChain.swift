//
//  ClipChain.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// The links of the chains among a document's clips, the parent chains or the track matte chains: `next` holds, for
// each clip in document order, the index of the next clip on its chain, nil where the chain ends.
struct ClipChain: Equatable, Sendable {
    // MARK: - Property
    let next: [Int?]

    // MARK: - Initializer
    init(next: [Int?]) {
        self.next = next
    }

    // MARK: - Public
    // The cycle the chain from `start` comes back into, as indices, or nil when the chain ends. The cycle starts at its
    // clip that comes first, so every clip on it gives the same cycle.
    func cycle(from start: Int) -> [Int]? {
        var chain = [start]
        var following = next[start]
        while let index = following {
            if let repeated = chain.firstIndex(of: index) {
                let cycle = Array(chain[repeated...])
                let first = cycle.firstIndex(of: cycle.min() ?? index) ?? 0

                return Array(cycle[first...] + cycle[..<first])
            }

            chain.append(index)
            following = next[index]
        }

        return nil
    }

    // MARK: - Private
}
