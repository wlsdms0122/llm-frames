//
//  ProbeFramesReport+MachineOutput.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// The object `probe --frames --json` prints: the probe object with `frames` after its last key, the media time of each
// frame in seconds to the microsecond, or `null` for a medium that has none.
extension ProbeFramesReport {
    // MARK: - Property
    package var machineOutput: JSONValue {
        let frames = JSONMember(key: "frames", value: frameTimes.map { .array($0.map(JSONValue.time)) } ?? .null)

        return .object(JSONObject(members: probe.machineMembers + [frames]))
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
