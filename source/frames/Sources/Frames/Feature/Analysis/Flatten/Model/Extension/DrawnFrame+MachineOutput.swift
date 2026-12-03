//
//  DrawnFrame+MachineOutput.swift
//  Frames
//
//  Created by JSilver on 11/25/26.
//

// `media`, `mediaTime`, `page` and `frameBlend`, the members a picture of a media file has in `evaluate` and in
// `locate`, with `locate`'s `point` between `mediaTime` and `page`. `frameBlend` is `{media, mediaTime, weight}`, or
// null for a picture that draws one frame.
extension DrawnFrame {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func machineOutput(point: JSONMember? = nil) -> [JSONMember] {
        [
            JSONMember(key: "media", value: .string(file)),
            JSONMember(key: "mediaTime", value: .time(mediaTime))
        ]
            + (point.map { [$0] } ?? [])
            + [
                JSONMember(key: "page", value: page.map { .number(Double($0)) } ?? .null),
                JSONMember(key: "frameBlend", value: blend.map(output(of:)) ?? .null)
            ]
    }

    // MARK: - Private
    private func output(of blend: DrawnFrameBlend) -> JSONValue {
        .object(JSONObject(members: [
            JSONMember(key: "media", value: .string(blend.file)),
            JSONMember(key: "mediaTime", value: .time(blend.mediaTime)),
            JSONMember(key: "weight", value: .number(blend.weight))
        ]))
    }
}
