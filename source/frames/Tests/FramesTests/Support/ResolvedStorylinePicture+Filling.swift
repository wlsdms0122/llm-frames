//
//  ResolvedStorylinePicture+Filling.swift
//  FramesTests
//
//  Created by JSilver on 11/18/26.
//

@testable import Frames

// The picture of a storyline entry that writes none of its transform, so it fills a frame of `size` exactly, with
// every static value a keyframe at `start`.
extension ResolvedStorylinePicture {
    // MARK: - Property
    // MARK: - Initializer
    init(
        crop: CarriedValue<Crop>,
        motion: ResolvedClipMotion? = nil,
        filter: TimedValue = .off,
        filling size: Size,
        from start: Double
    ) {
        self.init(
            placement: .transform(
                box: ResolvedBox(
                    size: size,
                    position: KeyframeTrack(Keyframe(at: start, value: Point(x: size.width / 2, y: size.height / 2))),
                    anchor: Point(x: size.width / 2, y: size.height / 2)
                ),
                scale: KeyframeTrack(Keyframe(at: start, value: .identity)),
                rotation: KeyframeTrack(Keyframe(at: start, value: 0))
            ),
            crop: crop,
            mask: nil,
            trackMatte: nil,
            motion: motion,
            filter: filter,
            opacity: KeyframeTrack(Keyframe(at: start, value: 1)),
            blend: "normal",
            radius: .off,
            border: .off,
            shadow: .off
        )
    }

    // MARK: - Public
    // MARK: - Private
}
