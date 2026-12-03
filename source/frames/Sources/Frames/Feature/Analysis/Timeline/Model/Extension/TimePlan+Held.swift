//
//  TimePlan+Held.swift
//  Frames
//
//  Created by JSilver on 12/2/26.
//

// Where a planned clip's parent is not shown, so the transform the clip takes from it holds (FRAMES-10), which
// `timeline` reports as `held` (FRAMES-23). A clip is shown over its visible window outside its uncovered ranges and
// where its own parent is shown, and a storyline clip over its drawn range, at whose edges its transform holds.
extension TimePlan {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // ParentFinder has ruled out a cycle, so the chain ends.
    func held(of clip: ClipPlan) -> [TimeRange] {
        guard let parent = clip.parent else { return [] }

        return clip.visible.subtracting(shown(parent))
    }

    // MARK: - Private
    private func shown(_ parent: ClipParent) -> [TimeRange] {
        switch parent {
        case let .storyline(index, _):
            return [storyline[index].drawn]

        case let .clip(index, _):
            let clip = clips[index]
            return clip.visible.subtracting(clip.uncovered + held(of: clip))
        }
    }
}
