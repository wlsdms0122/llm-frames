//
//  ClipMotion.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A clip's motion bound to the media time of the motion's media (FRAMES-12 The motion): `mediaTime` is the timestamp of
// the reference frame, `spans` the spans in time order, each at the timestamps of the frames its samples name, and
// `frameTimes` the timestamps of every frame of the motion's media, at least one, which give the frame a media time
// shows. A frame no span covers takes the motion of the last covered frame before it, and of the first where none is
// before it, as a handle past the end of the media holds its edge frame (FRAMES-12 Where no span covers).
struct ClipMotion: Equatable, Sendable {
    // MARK: - Property
    let mediaTime: Double
    let spans: [ClipMotionSpan]
    let frameTimes: [Double]

    // The motion's values on the reference frame, which a span covers.
    var reference: ClipMotionSample {
        sample(onFrame: mediaTime)
    }

    // Whether the data holds quads, on every sample alike.
    var hasQuads: Bool {
        spans[0].samples[0].quad != nil
    }

    // MARK: - Initializer
    init(
        mediaTime: Double,
        spans: [ClipMotionSpan],
        frameTimes: [Double]
    ) {
        self.mediaTime = mediaTime
        self.spans = spans
        self.frameTimes = frameTimes
    }

    // MARK: - Public
    // The timestamp of the frame shown at the media time: the last frame at or before it, or the first, compared to the
    // microsecond as the frame drawn is picked, so the motion and the picture come from the same frame.
    func frameTime(atMediaTime time: Double) -> Double {
        frameTimes[FramePick(frameTimes: frameTimes, at: time).index]
    }

    // Whether a span covers the frame shown at the media time.
    func covers(mediaTime time: Double) -> Bool {
        let frame = frameTime(atMediaTime: time)

        return spans.contains { $0.covers(frame) }
    }

    // The motion's values on the frame shown at the media time.
    func sample(atMediaTime time: Double) -> ClipMotionSample {
        sample(onFrame: frameTime(atMediaTime: time))
    }

    // The motion on the frame shown at the media time.
    func similarity(atMediaTime time: Double) -> Similarity {
        Similarity(from: reference, to: sample(atMediaTime: time))
    }

    // The homography on the same frame: H(quad on the reference frame → quad on the frame) where the data holds quads
    // (FRAMES-27 The homography), and the motion where it holds none. Nil where a quad is not strictly convex, which
    // resolve lets through on no frame and a resolved document read back does not check.
    func homography(atMediaTime time: Double) -> Homography? {
        homography(on: sample(atMediaTime: time))
    }

    func homography(on sample: ClipMotionSample) -> Homography? {
        guard let quad = sample.quad, let referenceQuad = reference.quad else {
            return Homography(Similarity(from: reference, to: sample).transform)
        }

        return Homography(from: referenceQuad, to: quad)
    }

    // MARK: - Private
    // The motion's values on the frame at the timestamp: those of the span that covers it, or of the last covered frame
    // before it, or of the first covered frame where none is before it.
    private func sample(onFrame frameTime: Double) -> ClipMotionSample {
        if let span = spans.first(where: { $0.covers(frameTime) }) {
            return span.sample(at: frameTime)
        }
        if let before = spans.last(where: { $0.end.roundedTime < frameTime.roundedTime }) {
            return before.samples[before.samples.count - 1]
        }

        return spans[0].samples[0]
    }
}
