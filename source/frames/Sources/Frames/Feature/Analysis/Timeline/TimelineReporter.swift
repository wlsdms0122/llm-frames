//
//  TimelineReporter.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

import Foundation

// Plans a sequence without rendering and reports its time as `timeline` prints it, with every window as clip motion
// leaves it. It stops wherever the plan does. A resolved document is reported as it is written: it keeps no names, so
// its presets are nil, it holds an audio clip only as sound, so it reports none, it writes every instant in sequence
// time and keeps no clip's instant, and it pins an image sequence's frame times and no rate. Media is named by its
// pinned path in both. A clip's `source` is read from what it writes, and in a resolved document from its pinned
// ranges. Asked at a sequence time, which may lie outside the sequence, every entry also gives what its time map gives
// there (FRAMES-8) and where it lies there, which the sequence as resolve builds it gives, and a nested document is
// reported at the media time its clip shows. The sequence nested at a place is reported as it is planned or
// resolved there, at a time on its own clock.
package struct TimelineReporter: Sendable {
    // MARK: - Property
    private let planner: DocumentPlanner
    private let motions = ClipMotionPlanner()

    // MARK: - Initializer
    package init(planner: DocumentPlanner) {
        self.planner = planner
    }

    // MARK: - Public
    package func report(
        of document: JSONValue,
        theme: String? = nil,
        arguments: ArgumentFile? = nil,
        at time: Double? = nil,
        nested place: String? = nil
    ) throws -> TimelineReport {
        let plan = try planner.plan(document, theme: theme, arguments: arguments)
        guard let place else { return try report(of: plan, at: time) }
        guard let nested = plan.nestedPlan(at: place) else { throw AnalysisError.notNested(place: place) }

        return try report(of: nested, at: time)
    }

    package func report(
        of sequence: ResolvedSequence,
        nested place: String,
        at time: Double? = nil
    ) throws -> TimelineReport {
        guard let nested = sequence.nestedSequence(at: place) else { throw AnalysisError.notNested(place: place) }

        return report(of: nested, at: time)
    }

    // At a time the plan is built into the sequence resolve would write, without reading a file to pin it, to find where
    // each clip lies.
    func report(
        of plan: SequencePlan,
        at time: Double? = nil
    ) throws -> TimelineReport {
        let timePlan = plan.time
        let sampler = try time.map { _ in
            TimelineGeometrySampler(sequence: try ResolvedSequence(plan: plan, hashes: PlaceholderHasher()))
        }
        let instant = time.flatMap { time in sampler.map { (time: time, sampler: $0) } }
        let written = timePlan.sequence.storyline.flatMap(\.connected) + timePlan.sequence.clips

        return TimelineReport(
            duration: timePlan.duration,
            time: time,
            storyline: try timePlan.storyline.indices.map { index in
                let clip = timePlan.storyline[index]
                return try entry(
                    of: clip,
                    written: timePlan.sequence.storyline[index].media,
                    content: plan.storyline[index],
                    sound: sound(at: clip.place, in: plan),
                    ownSpace: timePlan.ownSpace(of: clip),
                    // A storyline clip with a corner pin is placed in the frame, which has no media for a motion to lie on.
                    motion: timePlan.sequence.storyline[index].cornerPin == nil
                        ? motions.source(of: clip).map { motion($0, fps: timePlan.fps) }
                        : nil,
                    at: instant
                )
            },
            clips: try timePlan.clips.indices.map { index in
                let clip = timePlan.clips[index]
                let isVisualMedia = if case let .media(kind) = clip.kind { kind != .audio } else { false }
                let range = isVisualMedia ? sound(at: clip.place, in: plan) : nil
                return try entry(
                    of: clip,
                    written: written[index],
                    geometry: plan.clips[index],
                    sound: range,
                    plan: timePlan,
                    at: instant
                )
            }
        )
    }

    package func report(
        of sequence: ResolvedSequence,
        at time: Double? = nil
    ) -> TimelineReport {
        let storyline = sequence.storyline.entries
        let sampler = TimelineGeometrySampler(sequence: sequence)

        return TimelineReport(
            duration: sequence.format.duration,
            time: time,
            storyline: storyline.indices.map { index in
                entry(
                    of: storyline[index],
                    outgoing: storyline.indices.contains(index + 1) ? storyline[index + 1] : nil,
                    sound: sound(at: storyline[index].place, in: sequence),
                    ownSpace: sequence.ownSpace(of: storyline[index]),
                    sampler: sampler,
                    at: time
                )
            },
            clips: sequence.clips.map { entry(of: $0, sequence: sequence, sampler: sampler, at: time) }
        )
    }

    // MARK: - Private
    private func sound(
        at place: Place,
        in plan: SequencePlan
    ) -> TimeRange? {
        plan.sound.first { $0.place == place }?.range
    }

    private func entry(
        of clip: StorylinePlan,
        written: ClipMedia?,
        content: StorylineContent,
        sound: TimeRange?,
        ownSpace: CoordinateSpace,
        motion: TimelineMotion?,
        at instant: (time: Double, sampler: TimelineGeometrySampler)?
    ) throws -> TimelineStorylineEntry {
        let media = clip.source.media
        let shown = instant.map { time, sampler in
            let mediaTime = clip.mediaTime(atSequenceTime: time)

            return TimelineStorylineTime(
                clipTime: clip.map.clipTime(atSequenceTime: time),
                mediaTime: media.map { shownTime(of: $0, at: mediaTime) },
                frameBlend: media.flatMap { frameBlend(of: $0, at: mediaTime) },
                geometry: sampler.geometry(at: clip.place.description, time: time)
            )
        }

        return TimelineStorylineEntry(
            place: clip.place.description,
            id: clip.id,
            kind: clip.source.kind.label,
            media: media.flatMap(file(of:)),
            page: media.flatMap(page(of:)),
            fps: media.flatMap(rate(of:)),
            instant: clip.instant,
            clock: TimelineClock(clip: clip.place.description, map: clip.map),
            space: .output,
            ownSpace: ownSpace,
            motion: motion,
            edit: clip.edit,
            drawn: clip.drawn,
            clip: clip.source.clipRange,
            source: source(of: clip, written: written),
            sound: sound,
            speed: clip.source.speed,
            isTimeRemapped: clip.timeRemap != nil,
            transition: clip.transition.map { TimelineTransition(preset: $0.preset, seconds: $0.seconds) },
            time: shown,
            nested: try content.nested.map { try report(of: $0, at: shown?.mediaTime) }
        )
    }

    // A media clip without a clock is a still, and an audio clip has no picture, so it writes no coordinates.
    private func entry(
        of clip: ClipPlan,
        written: Clip,
        geometry: ClipGeometry,
        sound: TimeRange?,
        plan: TimePlan,
        at instant: (time: Double, sampler: TimelineGeometrySampler)?
    ) throws -> TimelineClipEntry {
        let animation = clip.animation
        let parent: String? = switch clip.parent {
        case let .storyline(index, _):
            plan.storyline[index].place.description

        case let .clip(index, _):
            plan.clips[index].place.description

        case nil:
            nil
        }
        let isSound = clip.kind == .media(.audio)
        let shown = instant.map { time, sampler in
            let mediaTime = clip.mediaClock?.mediaTime(atSequenceTime: time) ?? 0

            return TimelineClipTime(
                mediaTime: clip.media.map { shownTime(of: $0, at: mediaTime) },
                frameBlend: clip.media.flatMap { frameBlend(of: $0, at: mediaTime) },
                geometry: sampler.geometry(at: clip.place.description, time: time)
            )
        }

        return TimelineClipEntry(
            place: clip.place.description,
            id: clip.id,
            kind: clip.kind.label,
            media: clip.media.flatMap(file(of:)),
            page: clip.media.flatMap(page(of:)),
            fps: clip.media.flatMap(rate(of:)),
            instant: clip.instant,
            clock: TimelineClock(clip: clip.storyline.map { plan.storyline[$0].place.description }, map: clip.clock),
            space: isSound ? nil : plan.space(givenBy: clip.parent),
            ownSpace: isSound ? nil : plan.ownSpace(of: clip),
            motion: isSound ? nil : motions.source(of: clip, in: plan).map { motion($0, fps: plan.fps) },
            visible: clip.visible,
            uncovered: clip.uncovered,
            held: plan.held(of: clip),
            source: source(of: clip, written: written),
            sound: sound,
            lane: lane(of: geometry.appearance.drawing),
            storyline: clip.storyline.map { plan.storyline[$0].place.description },
            parent: parent,
            animation: animation.isEmpty
                ? nil
                : TimelineAnimation(
                    entrance: animation.entrance.map(span),
                    loop: animation.loop.map(span),
                    exit: animation.exit.map(span),
                    units: animation.units
                ),
            time: shown,
            nested: try geometry.nested.map { try report(of: $0, at: shown?.mediaTime) }
        )
    }

    // A storyline clip of timed media asks for its clip range, or with `timeRemap` the values its keys give over its edit
    // range. Its end is its own where it writes an `out` the media's end does not cut, and otherwise the media's.
    private func source(
        of clip: StorylinePlan,
        written: ClipMedia?
    ) -> TimelineSource? {
        guard let media = clip.source.media, !media.kind.isStill else { return nil }

        let range = clip.source.clipRange
        let isOwnEnd = written?.out == range.end
        guard let timeRemap = clip.timeRemap else {
            return TimelineSource(start: range.start, end: isOwnEnd ? range.end : nil)
        }

        let values = timeRemap.range(over: clip.edit)
        return TimelineSource(start: values.lowerBound, end: isOwnEnd ? values.upperBound : nil)
    }

    // `out` is the one the clip writes. An `out` the media's end cuts ends where the media does, and so do a single
    // start's window and a loop's period without `out`, so their end is the media's. Any other clip without `out` is held.
    private func source(
        of clip: ClipPlan,
        written: Clip
    ) -> TimelineSource? {
        guard case let .played(played) = clip.timing else {
            return clip.timing.map { source(of: $0, over: clip.visible) }
        }

        let out = written.content.playedMedia?.out
        let isCut = out.map { $0 != played.out } ?? false
        let isSingleStart = if case .start = written.at { true } else { false }
        guard !isCut, out != nil || !(played.loop || isSingleStart) else {
            return TimelineSource(start: source(of: played, over: clip.visible, out: played.out).start, end: nil)
        }

        return source(of: played, over: clip.visible, out: out)
    }

    private func source(
        of media: ResolvedStorylineMedia,
        clip: ResolvedStorylineClip,
        edit: TimeRange
    ) -> TimelineSource? {
        guard !kind(of: media.media).isStill else { return nil }
        guard let timeRemap = media.timeRemap else { return TimelineSource(start: clip.in, end: clip.out) }

        return source(of: timeRemap, over: edit)
    }

    private func source(
        of timing: MediaTiming,
        over range: TimeRange
    ) -> TimelineSource {
        switch timing {
        case let .played(played):
            source(of: played, over: range, out: played.out)

        case let .remapped(_, timeRemap):
            source(of: timeRemap, over: range)
        }
    }

    // `in + (s - s0) × speed` over `range`, past `out` wrapped into `[in, out)` by a loop and held at `out` otherwise,
    // and without `out` neither.
    private func source(
        of played: PlayedRange,
        over range: TimeRange,
        out: Double?
    ) -> TimelineSource {
        let first = played.map.clipTime(atSequenceTime: range.start)
        let last = played.map.clipTime(atSequenceTime: range.end)
        guard let out else { return TimelineSource(start: first, end: last) }
        guard played.loop else { return TimelineSource(start: min(first, out), end: min(last, out)) }

        let start = played.in + (first - played.in).truncatingRemainder(dividingBy: out - played.in)
        let end = start + last - first
        return end <= out ? TimelineSource(start: start, end: end) : TimelineSource(start: played.in, end: out)
    }

    // Eases that overshoot carry the values past their keys.
    private func source(
        of timeRemap: KeyframeTrack<Double>,
        over range: TimeRange
    ) -> TimelineSource {
        let values = timeRemap.range(over: range)
        return TimelineSource(start: values.lowerBound, end: values.upperBound)
    }

    private func motion(
        _ source: MotionMedia,
        fps: Double
    ) -> TimelineMotion {
        let frames = motions.shownFrames(of: source, fps: fps)
        return TimelineMotion(clip: source.place.description, first: frames.lowerBound, last: frames.upperBound)
    }

    private func span(_ span: PresetSpan) -> TimelineSpan {
        TimelineSpan(preset: span.preset, length: span.span.length)
    }

    // A resolved document holds an audio clip only as sound, so every clip it draws from media is visual media.
    private func sound(
        at place: String,
        in sequence: ResolvedSequence
    ) -> TimeRange? {
        sequence.audio.first { $0.place == place }.map { TimeRange(start: $0.start, end: $0.end) }
    }

    // A clip is drawn from the start of its incoming transition to the end of its outgoing one.
    private func entry(
        of clip: ResolvedStorylineClip,
        outgoing: ResolvedStorylineClip?,
        sound: TimeRange?,
        ownSpace: CoordinateSpace,
        sampler: TimelineGeometrySampler,
        at time: Double?
    ) -> TimelineStorylineEntry {
        let edit = TimeRange(start: clip.start, end: clip.end)
        let drawn = TimeRange(
            start: clip.transition?.start ?? clip.start,
            end: outgoing?.transition?.end ?? clip.end
        )
        let media: ResolvedStorylineMedia? = if case let .media(media) = clip.content { media } else { nil }
        let shown = time.map { time in
            TimelineStorylineTime(
                clipTime: clip.map.clipTime(atSequenceTime: time),
                mediaTime: media.map { shownTime(of: $0.media, at: clip.mediaTime(at: time)) },
                frameBlend: media.flatMap { media in
                    frameBlend(of: media.media, isFrameBlended: media.isFrameBlended, at: clip.mediaTime(at: time))
                },
                geometry: sampler.geometry(at: clip.place, time: time)
            )
        }

        return TimelineStorylineEntry(
            place: clip.place,
            id: clip.id,
            kind: (media.map { ClipKind.media(kind(of: $0.media)) } ?? .solid).label,
            media: media.flatMap { file(of: $0.media) },
            page: media.flatMap { page(of: $0.media) },
            fps: nil,
            instant: nil,
            clock: .sequence,
            space: .output,
            ownSpace: ownSpace,
            motion: nil,
            edit: edit,
            drawn: drawn,
            clip: TimeRange(start: clip.in, end: clip.out),
            source: media.flatMap { source(of: $0, clip: clip, edit: edit) },
            sound: sound,
            speed: clip.speed,
            isTimeRemapped: media?.timeRemap != nil,
            transition: clip.transition.map { TimelineTransition(preset: nil, seconds: $0.end - $0.start) },
            time: shown,
            nested: media.flatMap { nestedReport(of: $0.media, at: shown?.mediaTime) }
        )
    }

    private func entry(
        of clip: ResolvedClip,
        sequence: ResolvedSequence,
        sampler: TimelineGeometrySampler,
        at time: Double?
    ) -> TimelineClipEntry {
        let animation = clip.animation
        let parent = clip.parent.flatMap { id in
            sequence.storyline.entries.first { $0.id == id }?.place ?? sequence.clips.first { $0.id == id }?.place
        }
        let media: ResolvedMediaClip? = if case let .picture(.media(media), _, _) = clip.content { media } else { nil }
        let shown = time.map { time in
            TimelineClipTime(
                mediaTime: media.map { shownTime(of: $0.media, at: $0.mediaTime(at: time)) },
                frameBlend: media.flatMap { media in
                    frameBlend(of: media.media, isFrameBlended: media.isFrameBlended, at: media.mediaTime(at: time))
                },
                geometry: sampler.geometry(at: clip.place, time: time)
            )
        }

        return TimelineClipEntry(
            place: clip.place,
            id: clip.id,
            kind: kind(of: clip.content),
            media: media.flatMap { file(of: $0.media) },
            page: media.flatMap { page(of: $0.media) },
            fps: nil,
            instant: nil,
            clock: .sequence,
            space: sequence.space(givenBy: clip.parent),
            ownSpace: sequence.ownSpace(of: clip),
            motion: nil,
            visible: TimeRange(start: clip.start, end: clip.end),
            uncovered: clip.uncovered,
            held: sequence.held(of: clip),
            source: media?.timing.map { source(of: $0, over: TimeRange(start: clip.start, end: clip.end)) },
            sound: media == nil ? nil : sound(at: clip.place, in: sequence),
            lane: lane(of: clip.content),
            storyline: clip.storyline.map { sequence.storyline.entries[$0].place },
            parent: parent,
            animation: animation == .none
                ? nil
                : TimelineAnimation(
                    entrance: animation.entrance.map(span),
                    loop: animation.loop.map(span),
                    exit: animation.exit.map(span),
                    units: animation.units
                ),
            time: shown,
            nested: media.flatMap { nestedReport(of: $0.media, at: shown?.mediaTime) }
        )
    }

    private func span(_ span: AnimationSpan) -> TimelineSpan {
        TimelineSpan(preset: nil, length: span.length)
    }

    // The kind of a storyline clip's media, as far as what it shows tells it: pinned media is a video, an image or a page
    // by what it pins.
    private func kind(of media: ResolvedMediaContent) -> MediaKind {
        switch media {
        case .nested:
            .sequence

        case let .pinned(pinned):
            MediaKind(pinned: pinned)
        }
    }

    // The lane a planned clip's picture is stacked in, nil for a null and an audio clip, which draw none.
    private func lane(of drawing: ClipDrawing) -> Int? {
        guard case let .picture(composite) = drawing else { return nil }

        return composite.lane
    }

    // The lane a clip's picture is stacked in, nil for a null, which draws none.
    private func lane(of content: ResolvedClipContent) -> Int? {
        switch content {
        case let .picture(_, _, composite), let .adjustment(_, _, composite):
            composite.lane

        case .null:
            nil
        }
    }

    // The kind a clip was written as, as far as what it draws tells it: a media clip without timing shows a still.
    private func kind(of content: ResolvedClipContent) -> String {
        switch content {
        case .picture(.title, _, _):
            ClipKind.title.label

        case let .picture(.shape(shape), _, _):
            ClipKind.shape(shape.kind.rawValue).label

        case .adjustment:
            ClipKind.adjust.label

        case .null:
            ClipKind.null.label

        case let .picture(.media(clip), _, _):
            switch clip.media {
            case .nested:
                ClipKind.media(.sequence).label

            case let .pinned(media):
                ClipKind.media(clip.timing != nil ? .video : media.page != nil ? .page : .image).label
            }
        }
    }

    // An image sequence is pinned as its frame files, so it is named by the directory that holds them.
    private func file(of media: ResolvedMediaContent) -> String? {
        guard case let .pinned(pinned) = media else { return nil }

        switch pinned.source {
        case let .file(file, _):
            return file.path

        case let .imageSequence(files, _):
            return files.first.map { URL(fileURLWithPath: $0.path).deletingLastPathComponent().path }

        case let .page(file, _):
            return file.path
        }
    }

    // The media time an entry gives where its time map gives `mediaTime`: the pinned time of the frame shown there, the
    // one `evaluate` names (FRAMES-23), 0 for a still, which has one picture, and `mediaTime` itself for a nested
    // sequence, which picks no frame of its own, and for sound, which has no frames.
    private func shownTime(
        of media: MediaPlan,
        at mediaTime: Double
    ) -> Double {
        guard case let .file(file) = media.source, media.kind != .audio else { return mediaTime }

        return file.frameTime(at: mediaTime) ?? 0
    }

    private func shownTime(
        of media: ResolvedMediaContent,
        at mediaTime: Double
    ) -> Double {
        guard case let .pinned(pinned) = media else { return mediaTime }

        return pinned.frameTime(at: mediaTime) ?? 0
    }

    // The frame after the one shown at `mediaTime` and its weight, where the clip has `frameBlending` and shows the
    // mixed picture of the two there (FRAMES-31), as `evaluate` gives them.
    private func frameBlend(
        of media: MediaPlan,
        at mediaTime: Double
    ) -> TimelineFrameBlend? {
        guard media.isFrameBlended == true, case let .file(file) = media.source else { return nil }

        return TimelineFrameBlend(frameTimes: file.frameTimes, at: mediaTime)
    }

    private func frameBlend(
        of media: ResolvedMediaContent,
        isFrameBlended: Bool?,
        at mediaTime: Double
    ) -> TimelineFrameBlend? {
        guard isFrameBlended == true, case let .pinned(pinned) = media, let frameTimes = pinned.frameTimes else {
            return nil
        }

        return TimelineFrameBlend(frameTimes: frameTimes, at: mediaTime)
    }

    // A nested sequence has no file of its own.
    private func file(of media: MediaPlan) -> String? {
        guard case let .file(file) = media.source else { return nil }

        return file.path
    }

    // An image sequence is read at the rate its media form writes, and every other medium's files give its rate.
    private func rate(of media: MediaPlan) -> Double? {
        guard case let .file(file) = media.source else { return nil }
        guard case let .imageSequence(_, _, fps, _, _) = file.kind else { return nil }

        return fps
    }

    private func page(of media: MediaPlan) -> Int? {
        guard case let .file(file) = media.source else { return nil }

        return file.page
    }

    private func page(of media: ResolvedMediaContent) -> Int? {
        guard case let .pinned(pinned) = media else { return nil }

        return pinned.page
    }

    private func nestedReport(
        of media: ResolvedMediaContent,
        at time: Double?
    ) -> TimelineReport? {
        guard case let .nested(sequence) = media else { return nil }

        return report(of: sequence, at: time)
    }
}
