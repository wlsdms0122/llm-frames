//
//  TrackReporter.swift
//  Tracking
//
//  Created by JSilver on 11/17/26.
//

import ToolSupport

// Tracks a target in a video or an image sequence from media time `--at` with a tracker, and reports it as motion
// data. The target is JSON text, a rect area or a quadrilateral in a corner pin's order, which a tracker that tracks
// in perspective tracks as a plane. It is tracked over the whole medium, or over the frames shown from `--at` to
// `--to`, either way. A directory is an image sequence, read as a video at the rate `fps` gives it. The medium is read
// in `colorSpace` where `--color-space` names one. A target tracked on no frame stops, since the motion data's time
// is the frame at `--at`, which a span covers.
struct TrackReporter {
    // MARK: - Property
    private static let areaOption = "--area"
    private static let quadOption = "--quad"

    private let reader: any MediaReader

    // MARK: - Initializer
    init(reader: any MediaReader) {
        self.reader = reader
    }

    // MARK: - Public
    func report(
        of path: String,
        fps: Double? = nil,
        target: TrackTarget,
        at time: Double,
        to end: Double? = nil,
        colorSpace: String? = nil,
        tracker: TrackerName = .point,
        minimumConfidence: Double = TrackOptions.defaultMinimumConfidence,
        belowConfidence action: BelowConfidenceAction = .continue
    ) throws -> TrackReport {
        let (quad, option) = try self.quad(of: target)
        let media = try MediaArgument(path: path, fps: fps)
        let medium = try reader.frames(of: media)
        guard time.roundedTime >= 0 else {
            throw TrackError.beforeMediaStart(option: "--at", time: time, file: path)
        }
        guard time.roundedTime < medium.duration.roundedTime else {
            throw TrackError.atOrAfterMediaEnd(option: "--at", time: time, file: path, end: medium.duration)
        }
        if let end {
            guard end.roundedTime >= 0 else {
                throw TrackError.beforeMediaStart(option: "--to", time: end, file: path)
            }
            guard end.roundedTime <= medium.duration.roundedTime else {
                throw TrackError.afterMediaEnd(option: "--to", time: end, file: path, end: medium.duration)
            }
        }

        let first = end.map { min(time, $0) } ?? 0
        let last = end.map { max(time, $0) } ?? medium.duration
        let range = medium.frameTimes[medium.frameIndex(at: first)]...last
        let pictures = reader.pictures(of: media, frameTimes: medium.frameTimes, colorSpace: colorSpace)
        let (frames, ends) = try TargetTracker(tracker: tracker.tracker)
            .track(
                quad,
                in: medium,
                pictures: pictures,
                atMediaTime: time,
                over: range,
                stoppingBelow: action == .stop ? minimumConfidence : nil
            )
        guard
            let reference = frames.lastIndex(where: { $0.time.roundedTime <= time.roundedTime }) ?? frames.indices.first
        else {
            throw TrackError.targetNotTracked(option: option, time: time, file: path)
        }

        return TrackReport(
            time: time,
            frames: frames,
            reference: reference,
            holdsQuads: tracker.measuresPerspective,
            minimumConfidence: minimumConfidence,
            ends: ends
        )
    }

    // MARK: - Private
    // The target's quadrilateral, and the option that gives it, which its messages name.
    private func quad(of target: TrackTarget) throws -> (quad: Quad, option: String) {
        switch target {
        case let .area(text):
            (Quad(try area(text)), Self.areaOption)

        case let .quad(text):
            (try quad(text), Self.quadOption)
        }
    }

    // The rectangle as JSON text, four numbers whose width and height are above 0. `--area` takes a rect area alone,
    // since there is no document whose clip a clip area could name.
    private func area(_ text: String) throws -> Rectangle {
        let value = try JSONReader(file: Self.areaOption).read(text)
        guard let items = value.arrayValue, items.count == 4 else {
            throw TrackError.areaForm(place: Self.areaOption, found: value)
        }

        let numbers = try items.enumerated().map { index, item in
            let place = "\(Self.areaOption)[\(index)]"
            let isSize = index >= 2
            guard let number = item.numberValue else {
                throw TrackError.areaNumber(place: place, found: item, isSize: isSize)
            }
            guard !isSize || number > 0 else { throw TrackError.areaSize(place: place, size: number) }

            return number
        }

        return Rectangle(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
    }

    // The quadrilateral as JSON text, four points of two numbers in a corner pin's order, strictly convex, since a
    // tracker tracks it as a plane.
    private func quad(_ text: String) throws -> Quad {
        let value = try JSONReader(file: Self.quadOption).read(text)
        guard let items = value.arrayValue, items.count == 4 else { throw TrackError.quadForm }

        let points = try items.map { item in
            guard
                let numbers = item.arrayValue,
                numbers.count == 2,
                let x = numbers[0].numberValue,
                let y = numbers[1].numberValue
            else {
                throw TrackError.quadForm
            }

            return Point(x: x, y: y)
        }
        let quad = Quad(topLeft: points[0], topRight: points[1], bottomRight: points[2], bottomLeft: points[3])
        guard quad.orientation != nil else { throw TrackError.quadNotConvex }

        return quad
    }
}
