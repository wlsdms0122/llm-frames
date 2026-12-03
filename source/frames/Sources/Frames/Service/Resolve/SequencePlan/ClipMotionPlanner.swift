//
//  ClipMotionPlanner.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// Plans the motion of each clip with `motion` (FRAMES-12). A clip's motion data names the reference frame by its `time`
// and gives spans of samples on the frames of the motion's media: a storyline or media clip's own video or image
// sequence and any other clip's parent's. Resolve checks the data and pins each sample at the timestamp of the frame it
// names, and fits nothing. A storyline clip whose edit range shows a frame no span covers stops, and a connected or
// sequence clip is visible at the instants that show a frame a span covers: its window runs from the first such instant
// to the last, and the runs of instants between that show a frame no span covers are where it is left out.
struct ClipMotionPlanner: Sendable {
    // MARK: - Property
    // Sequence times are sums and quotients of media times, taken to the microsecond a frame is picked at, so a frame
    // boundary may miss an edit point by half of one.
    private static let tolerance = Double.timeResolution / 2

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    func plan(_ time: TimePlan) throws -> ClipMotionPlan {
        let storyline = try time.storyline.indices.map { index in
            try motion(time.storyline[index], written: time.sequence.storyline[index], fps: time.fps)
        }

        let written = time.sequence.storyline.flatMap(\.connected) + time.sequence.clips
        let clips = try time.clips.indices.map { index in
            try motion(time.clips[index], written: written[index], time: time, fps: time.fps)
        }

        return ClipMotionPlan(
            time: time.replacingClips(clips.map(\.plan)),
            storyline: storyline,
            clips: clips.map(\.motion)
        )
    }

    // The motion's media of a storyline clip: its own video or image sequence, needed where it is drawn, and nil for a
    // still, a solid or a compound clip.
    func source(of plan: StorylinePlan) -> MotionMedia? {
        media(of: plan).map { media in
            MotionMedia(place: plan.place, file: media.file, clock: media.clock, drawn: plan.drawn)
        }
    }

    // The motion's media of a connected or sequence clip: a media clip of video or image sequence without a corner pin
    // has its motion on its own, needed while it is visible, and any other clip, one with a corner pin included, on its
    // parent's, which must be the video or image sequence of a storyline clip or of a connected or sequence media clip
    // without a corner pin. Under a storyline clip it is needed where that clip is drawn, and under any other parent
    // while the clip is visible. Nil where there is none for a motion to lie on.
    func source(
        of plan: ClipPlan,
        in time: TimePlan
    ) -> MotionMedia? {
        if !plan.isPinned, let media = media(of: plan) {
            return MotionMedia(place: plan.place, file: media.file, clock: media.clock, drawn: plan.visible)
        }
        guard let parent = plan.parent, let media = media(of: parent, in: time) else { return nil }

        let place = switch parent {
        case let .storyline(index, _):
            time.storyline[index].place

        case let .clip(index, _):
            time.clips[index].place
        }
        return MotionMedia(
            place: place,
            file: media.file,
            clock: media.clock,
            drawn: drawn(under: parent, of: plan, in: time)
        )
    }

    // The timestamps of the first and the last frame of the motion's media that its clock shows over the range it is
    // needed, which `timeline` reports as `motion`.
    func shownFrames(
        of source: MotionMedia,
        fps: Double
    ) -> ClosedRange<Double> {
        let shown = shownMediaTimes(on: source.clock, drawn: source.drawn, fps: fps)
        let first = shown.min() ?? 0
        let last = shown.max() ?? 0
        return (source.file.frameTime(at: first) ?? first)...(source.file.frameTime(at: last) ?? last)
    }

    // MARK: - Private
    private func motion(
        _ plan: StorylinePlan,
        written: StorylineClip,
        fps: Double
    ) throws -> ClipMotion? {
        guard let data = written.motion else { return nil }

        let place = written.place.appending(key: "motion")
        let kind = PlaceKind.clip(plan.source.kind)
        guard let media = media(of: plan) else { throw ResolveError.motionWithoutVideo(place: place, kind: kind) }

        // A storyline clip with a corner pin stops where its corner pin is planned, naming the corner pin.
        let hasCornerPin = written.cornerPin != nil
        let motion = try self.motion(data, in: media.file, hasCornerPin: hasCornerPin, place: place, kind: kind)
        let ranges = coveredRanges(of: motion, over: plan.edit, on: media.clock, file: media.file, fps: fps)
        if let uncovered = uncoveredRanges(between: ranges, over: plan.edit).first {
            throw ResolveError.motionUncovered(place: place, kind: kind, uncovered: uncovered, edit: plan.edit)
        }

        return motion
    }

    private func motion(
        _ plan: ClipPlan,
        written: Clip,
        time: TimePlan,
        fps: Double
    ) throws -> (plan: ClipPlan, motion: TimedClipMotion?) {
        guard let data = written.motion else { return (plan, nil) }

        let place = written.place.appending(key: "motion")
        let kind = PlaceKind.clip(plan.kind)
        guard let media = source(of: plan, in: time) else {
            throw ResolveError.motionWithoutVideo(place: place, kind: kind)
        }

        let motion = try self.motion(data, in: media.file, hasCornerPin: plan.isPinned, place: place, kind: kind)
        let ranges = coveredRanges(of: motion, over: plan.visible, on: media.clock, file: media.file, fps: fps)

        return (
            try narrowed(plan, to: ranges, place: written.place),
            TimedClipMotion(motion: motion, file: media.file, clock: media.clock)
        )
    }

    // A connected or sequence clip is visible only where a span covers the frames it shows: from the first instant of
    // its window that shows a covered frame to the last, and left out between where it shows one no span covers.
    private func narrowed(
        _ plan: ClipPlan,
        to covered: [TimeRange],
        place: Place
    ) throws -> ClipPlan {
        guard let first = covered.first, let last = covered.last else {
            throw ResolveError.neverCovered(place: place, kind: .clip(plan.kind), visible: plan.visible)
        }

        let visible = TimeRange(start: first.start, end: last.end)
        return plan.narrowed(to: visible, uncovered: uncoveredRanges(between: covered, over: visible))
    }

    // The timestamp of the frame of the motion's media whose presentation interval holds `time`: from its timestamp to
    // the next frame's, and for the last frame one frame duration long. A time before the first frame or past the last
    // one names none.
    private func frameTime(
        named time: Double,
        in file: MediaFile
    ) -> Double? {
        let times = file.frameTimes
        let duration = file.fps.map { 1 / $0 } ?? (times.count > 1 ? times[times.count - 1] - times[times.count - 2] : 0)
        guard
            let first = times.first,
            let last = times.last,
            first.roundedTime <= time.roundedTime,
            time.roundedTime < (last + duration).roundedTime || time.roundedTime == last.roundedTime
        else {
            return nil
        }

        return file.frameTime(at: time)
    }

    // Motion data as the motion it gives: each sample at the timestamp of the media frame it names. A written sample is
    // a value, so a sample that names no frame, samples out of order or on one media frame, spans out of order or over
    // one frame, a quad on a frame a span covers that is not strictly convex or is mirrored from the reference frame's,
    // a `time` that names no frame or one no span covers, and quads on a clip without a corner pin stop.
    private func motion(
        _ data: MotionData,
        in file: MediaFile,
        hasCornerPin: Bool,
        place: Place,
        kind: PlaceKind
    ) throws -> ClipMotion {
        let spansPlace = place.appending(key: "spans")
        let refuseSample = { (span: Int, sample: Int, reason: MotionDataRefusal) in
            ResolveError.motionData(
                place: spansPlace.appending(index: span).appending(index: sample),
                kind: ClipKeyTable.motionSample.kind,
                reason: reason
            )
        }
        let refuseSpan = { (span: Int, reason: MotionDataRefusal) in
            ResolveError.motionData(
                place: spansPlace.appending(index: span),
                kind: ClipKeyTable.motionSpan,
                reason: reason
            )
        }

        var spans: [ClipMotionSpan] = []
        for (spanIndex, written) in data.spans.enumerated() {
            var samples: [ClipMotionSample] = []
            for (index, sample) in written.enumerated() {
                guard let time = frameTime(named: sample.time, in: file) else {
                    throw refuseSample(spanIndex, index, .outsideMedia)
                }

                if index > 0 {
                    guard sample.time > written[index - 1].time else { throw refuseSample(spanIndex, index, .outOfOrder) }
                    guard time.roundedTime != samples[index - 1].time.roundedTime else {
                        throw refuseSample(spanIndex, index, .sameFrame)
                    }
                }
                samples.append(sample.at(time))
            }

            let span = ClipMotionSpan(samples: samples)
            if let previous = spans.last {
                guard span.start.roundedTime != previous.end.roundedTime else {
                    throw refuseSample(spanIndex, 0, .sameFrame)
                }
                guard span.start.roundedTime > previous.start.roundedTime else {
                    throw refuseSpan(spanIndex, .spansOutOfOrder)
                }
                guard span.start.roundedTime > previous.end.roundedTime else { throw refuseSpan(spanIndex, .spansOverlap) }
            }
            spans.append(span)
        }

        let timePlace = place.appending(key: "time")
        guard let referenceTime = frameTime(named: data.time, in: file) else {
            throw ResolveError.motionTimeOutside(place: timePlace, kind: kind, time: data.time)
        }
        guard spans.contains(where: { $0.covers(referenceTime) }) else {
            throw ResolveError.motionData(place: timePlace, kind: kind.label, reason: .uncoveredTime(time: referenceTime))
        }

        let motion = ClipMotion(mediaTime: referenceTime, spans: spans, frameTimes: file.frameTimes)
        if motion.hasQuads {
            guard hasCornerPin else {
                throw ResolveError.quadWithoutCornerPin(
                    place: spansPlace.appending(index: 0).appending(index: 0).appending(key: "quad"),
                    kind: kind
                )
            }

            try checkQuads(of: motion, refuse: refuseSpan)
        }

        return motion
    }

    // On every frame a span covers, a sample's or interpolated, the quad is strictly convex and of the orientation of
    // the reference frame's quad, since two samples' quads can each pass while a frame between them does not.
    private func checkQuads(
        of motion: ClipMotion,
        refuse: (Int, MotionDataRefusal) -> ResolveError
    ) throws {
        let reference = motion.reference
        guard let referenceOrientation = reference.quad?.orientation else {
            throw refuse(motion.spans.firstIndex { $0.covers(reference.time) } ?? 0, .notConvex(time: reference.time))
        }

        for (index, span) in motion.spans.enumerated() {
            for frame in motion.frameTimes.filter(span.covers) {
                guard let quad = span.sample(at: frame).quad else { continue }
                guard let orientation = quad.orientation else { throw refuse(index, .notConvex(time: frame)) }
                guard orientation == referenceOrientation else {
                    throw refuse(index, .mirrored(time: frame, reference: reference.time))
                }
            }
        }
    }

    // The parts of `range` whose instants show a frame a span covers, in time order and apart. A clock whose media time
    // moves one way turns each run of covered frames back into sequence time, to the microsecond a frame is picked at,
    // open on a side where the run holds the first or the last frame of the media, which the clock holds beyond. Any
    // other clock need not show a run over one range, so each frame of the output in `range` is tested by the frame it
    // shows, the instants of the range before its first frame with that frame, and a range that holds no frame of the
    // output by its last instant.
    private func coveredRanges(
        of motion: ClipMotion,
        over range: TimeRange,
        on clock: MediaClock,
        file: MediaFile,
        fps: Double
    ) -> [TimeRange] {
        let covered = Set(motion.spans.flatMap { span in file.frameIndex(at: span.start)...file.frameIndex(at: span.end) })
        let lastMediaFrame = file.frameTimes.count - 1
        let turnedBack = runs(of: covered.sorted()).map { run -> TimeRange? in
            let start = run.lowerBound == 0
                ? -Double.infinity
                : clock.sequenceTime(ofMediaTime: file.frameTimes[run.lowerBound])?.roundedTime
            let end = run.upperBound >= lastMediaFrame
                ? Double.infinity
                : clock.sequenceTime(ofMediaTime: file.frameTimes[run.upperBound + 1])?.roundedTime

            return start.flatMap { start in end.map { end in TimeRange(start: start, end: end) } }
        }
        if turnedBack.allSatisfy({ $0 != nil }) {
            return turnedBack.compactMap { $0?.intersection(range) }
        }

        let firstFrame = Int((range.start * fps).rounded(.up))
        let lastFrame = max(Int((range.end * fps).rounded(.up)) - 1, firstFrame)
        let shown = (firstFrame...lastFrame).filter { frame in
            covered.contains(file.frameIndex(at: clock.mediaTime(atSequenceTime: range.held(Double(frame) / fps))))
        }
        return runs(of: shown).compactMap { run in
            TimeRange(
                start: run.lowerBound == firstFrame ? -.infinity : Double(run.lowerBound) / fps,
                end: run.upperBound == lastFrame ? .infinity : Double(run.upperBound + 1) / fps
            )
            .intersection(range)
        }
    }

    // Ascending indices as the runs of consecutive ones they hold.
    private func runs(of indices: [Int]) -> [ClosedRange<Int>] {
        indices.reduce(into: []) { runs, index in
            if let run = runs.last, run.upperBound + 1 == index {
                runs[runs.count - 1] = run.lowerBound...index
            } else {
                runs.append(index...index)
            }
        }
    }

    // The parts of `range` that none of `covered` holds, in time order, an edge within the tolerance of another taken
    // as met.
    private func uncoveredRanges(
        between covered: [TimeRange],
        over range: TimeRange
    ) -> [TimeRange] {
        let edges = [range.start] + covered.flatMap { [$0.start, $0.end] } + [range.end]

        return stride(from: 0, to: edges.count, by: 2)
            .map { index in TimeRange(start: edges[index], end: edges[index + 1]) }
            .filter { $0.length > Self.tolerance }
    }

    // The media times a clock shows on the frames of a drawn range and at its ends.
    private func shownMediaTimes(
        on clock: MediaClock,
        drawn: TimeRange,
        fps: Double
    ) -> [Double] {
        let first = Int((drawn.start * fps).rounded(.up))
        let last = Int((drawn.end * fps).rounded(.down))
        let frames = stride(from: first, through: last, by: 1)
        let times = [drawn.start] + frames.map { Double($0) / fps } + [drawn.end]

        return times.map(clock.mediaTime(atSequenceTime:))
    }

    // The video or image sequence a storyline clip plays, which has frames for a motion to lie on, and nil for a still,
    // a solid or a compound clip.
    private func media(of plan: StorylinePlan) -> (file: MediaFile, clock: MediaClock)? {
        guard
            plan.source.kind == .media(.video),
            let media = plan.source.media,
            case let .file(file) = media.source,
            let clock = plan.clock
        else {
            return nil
        }

        return (file, clock)
    }

    // The video or image sequence a connected or sequence media clip plays, nil for any other clip.
    private func media(of plan: ClipPlan) -> (file: MediaFile, clock: MediaClock)? {
        guard
            plan.kind == .media(.video),
            let media = plan.media,
            case let .file(file) = media.source,
            let clock = plan.mediaClock
        else {
            return nil
        }

        return (file, clock)
    }

    private func media(
        of parent: ClipParent,
        in time: TimePlan
    ) -> (file: MediaFile, clock: MediaClock)? {
        switch parent {
        case let .storyline(index, _):
            time.sequence.storyline[index].cornerPin == nil ? media(of: time.storyline[index]) : nil

        case let .clip(index, _):
            time.clips[index].isPinned ? nil : media(of: time.clips[index])
        }
    }

    private func drawn(
        under parent: ClipParent,
        of plan: ClipPlan,
        in time: TimePlan
    ) -> TimeRange {
        switch parent {
        case let .storyline(index, _):
            time.storyline[index].drawn

        case .clip:
            plan.visible
        }
    }
}
