//
//  ExtractReport+MachineOutput.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// `{"extract": <version>, scale, frames}`, the object `extract --json` prints: `scale` the pictures' pixels per media
// pixel, and each frame `{time, file}`, its time in seconds to the microsecond and the absolute path of its PNG.
extension ExtractReport {
    // MARK: - Property
    package var machineOutput: JSONValue {
        .object(JSONObject(members: [
            JSONMember(key: "extract", value: .string(FramesVersion.current)),
            JSONMember(key: "scale", value: .number(scale)),
            JSONMember(key: "frames", value: .array(frames.map(Self.written)))
        ]))
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
    private static func written(_ frame: ExtractedFrame) -> JSONValue {
        .object(JSONObject(members: [
            JSONMember(key: "time", value: .time(frame.time)),
            JSONMember(key: "file", value: .string(frame.file))
        ]))
    }
}
