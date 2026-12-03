//
//  MotionData.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// A clip's `motion` (FRAMES-12 Motion data): `time` is the media time of the reference frame, and `spans` every span's
// samples as written, their times not yet the timestamps of the frames they name and their defaults applied. The key
// check has passed the object, so it holds both keys and nothing else, and each sample its time and position.
struct MotionData: Equatable, Sendable {
    // MARK: - Property
    let time: Double
    let spans: [[ClipMotionSample]]

    // MARK: - Initializer
    init(
        time: Double,
        spans: [[ClipMotionSample]]
    ) {
        self.time = time
        self.spans = spans
    }

    init?(value: JSONValue) {
        guard
            let object = value.objectValue,
            let time = object["time"]?.numberValue,
            let spans = object["spans"]?.arrayValue
        else {
            return nil
        }

        self.init(
            time: time,
            spans: spans.map { span in (span.arrayValue ?? []).compactMap(Self.sample(of:)) }
        )
    }

    // MARK: - Public
    // MARK: - Private
    private static func sample(of value: JSONValue) -> ClipMotionSample? {
        guard
            let object = value.objectValue,
            let time = object["time"]?.numberValue,
            let position = object["position"].flatMap(point(of:))
        else {
            return nil
        }

        let quad = object["quad"]?.arrayValue?.compactMap(point(of:))
        return ClipMotionSample(
            time: time,
            position: position,
            scale: object["scale"]?.numberValue ?? 1,
            rotation: object["rotation"]?.numberValue ?? 0,
            quad: quad.flatMap { points in
                points.count == 4
                    ? Quad(topLeft: points[0], topRight: points[1], bottomRight: points[2], bottomLeft: points[3])
                    : nil
            }
        )
    }

    private static func point(of value: JSONValue) -> Point? {
        guard let numbers = value.arrayValue?.compactMap(\.numberValue), numbers.count == 2 else { return nil }

        return Point(x: numbers[0], y: numbers[1])
    }
}
