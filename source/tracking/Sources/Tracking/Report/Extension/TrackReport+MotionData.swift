//
//  TrackReport+MotionData.swift
//  Tracking
//
//  Created by JSilver on 11/17/26.
//

import ToolSupport

// `{time, spans}`, the motion data a clip's `motion` takes: the media time of `--at`, and the frames tracked as one
// span, a sample `{time, position, scale, rotation}` on each, with `quad` where the tracker measures perspective, a
// position as `[x, y]` and a quad as four points `[x, y]` in media pixels. Times are written to the microsecond, and
// positions, scales and rotations to the millionth, as frames writes its machine output, so floating point noise
// stays out of them.
extension TrackReport {
    // MARK: - Property
    var motionData: JSONValue {
        .object(JSONObject(members: [
            JSONMember(key: "time", value: .measure(time)),
            JSONMember(key: "spans", value: .array([.array(samples.map(output))]))
        ]))
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
    private func output(_ sample: MotionSample) -> JSONValue {
        let quad = sample.quad.map { quad in [JSONMember(key: "quad", value: self.quad(quad))] } ?? []

        return .object(JSONObject(members: [
            JSONMember(key: "time", value: .measure(sample.time)),
            JSONMember(key: "position", value: point(sample.position)),
            JSONMember(key: "scale", value: .measure(sample.scale)),
            JSONMember(key: "rotation", value: .measure(sample.rotation))
        ] + quad))
    }

    private func quad(_ quad: Quad) -> JSONValue {
        .array(quad.corners.map(point))
    }

    private func point(_ point: Point) -> JSONValue {
        .array([.measure(point.x), .measure(point.y)])
    }
}
