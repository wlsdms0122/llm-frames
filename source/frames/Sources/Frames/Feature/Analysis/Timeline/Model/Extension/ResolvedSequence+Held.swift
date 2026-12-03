//
//  ResolvedSequence+Held.swift
//  Frames
//
//  Created by JSilver on 12/2/26.
//

// Where a resolved clip's parent is not shown, so the transform the clip takes from it holds (FRAMES-10), by the rules
// the plan finds it by, with parents named by id.
extension ResolvedSequence {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // A resolved document holds no cycle, so the chain ends.
    func held(of clip: ResolvedClip) -> [TimeRange] {
        guard let parent = clip.parent, let shown = shown(parent) else { return [] }

        return TimeRange(start: clip.start, end: clip.end).subtracting(shown)
    }

    // MARK: - Private
    // Nil where no clip has the id.
    private func shown(_ parent: String) -> [TimeRange]? {
        if let index = storyline.entries.firstIndex(where: { $0.id == parent }) {
            return [storyline.drawnRange(ofEntry: index)]
        }
        guard let clip = clips.first(where: { $0.id == parent }) else { return nil }

        return TimeRange(start: clip.start, end: clip.end).subtracting(clip.uncovered + held(of: clip))
    }
}
