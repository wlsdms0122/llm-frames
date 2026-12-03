//
//  ClipMotionSpan.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A span of a clip's motion (FRAMES-12 Motion data): its samples in time order, at least one, each at the timestamp of
// the frame it names. It covers the frames of the motion's media from its first sample's frame to its last sample's.
package struct ClipMotionSpan: Equatable, Sendable {
    // MARK: - Property
    package let samples: [ClipMotionSample]

    // The timestamp of the first frame the span covers.
    var start: Double {
        samples[0].time
    }

    // The timestamp of the last frame the span covers.
    var end: Double {
        samples[samples.count - 1].time
    }

    // MARK: - Initializer
    package init(samples: [ClipMotionSample]) {
        self.samples = samples
    }

    // MARK: - Public
    // Whether the span covers the frame at the timestamp, compared to the microsecond a frame is picked at.
    func covers(_ frameTime: Double) -> Bool {
        start.roundedTime <= frameTime.roundedTime && frameTime.roundedTime <= end.roundedTime
    }

    // The motion on the frame at the timestamp: a sample's on a frame a sample names, and interpolated between the two
    // samples beside it on any other. A frame outside the span takes the sample at the end nearest it.
    func sample(at frameTime: Double) -> ClipMotionSample {
        let time = frameTime.roundedTime
        guard let next = samples.firstIndex(where: { $0.time.roundedTime >= time }) else {
            return samples[samples.count - 1].at(frameTime)
        }
        guard next > 0, samples[next].time.roundedTime != time else { return samples[next].at(frameTime) }

        return samples[next - 1].interpolated(to: samples[next], at: frameTime)
    }

    // MARK: - Private
}
