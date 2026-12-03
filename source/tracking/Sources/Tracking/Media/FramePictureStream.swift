//
//  FramePictureStream.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import ToolSupport

// The pictures of frames side by side, in time order, read from one run of `extract -` as each is asked for, while
// extract waits on the pipe to write the next. Each picture is checked to be of the frame probe gives at its time, so
// a quad lies in the pixels of the frame it is reported on. Let go of, it closes the stream and waits for extract,
// where a tracker that lost the target leaves pictures unread.
final class FramePictureStream: PictureWalk {
    // MARK: - Property
    private let process: FramesProcess
    private let reader: PictureStreamReader
    // The media times of the frames the stream holds, in time order.
    private let times: [Double]
    private let writer = JSONWriter()

    private var position = 0

    // MARK: - Initializer
    // `process` is the `extract -` whose stream holds the pictures of the frames at `times`.
    init(
        process: FramesProcess,
        times: [Double]
    ) {
        self.process = process
        self.reader = PictureStreamReader(descriptor: process.output.fileDescriptor)
        self.times = times
    }

    // MARK: - Public
    func next() throws -> GreyImage {
        guard position < times.count else { preconditionFailure("a walk reads no picture past its last frame") }
        let time = times[position]
        position += 1

        let picture: StreamPicture
        do {
            guard let read = try reader.next() else {
                throw TrackError.framesOutput(
                    command: "extract",
                    reason: "no picture of the frame at media second \(writer.number(time)) that probe gives"
                )
            }
            picture = read
        } catch {
            // An extract that failed ends its stream early or within a picture, and its own message says why.
            try process.finish()
            throw error
        }
        guard picture.time.roundedTime == time.roundedTime else {
            throw TrackError.framesOutput(
                command: "extract",
                reason: "a picture of media second \(writer.number(picture.time)) where probe gives the frame at "
                    + writer.number(time)
            )
        }
        guard let image = picture.image(), let grey = GreyImage(picture: image) else {
            throw TrackError.unreadablePicture(time: time)
        }

        return grey
    }

    // MARK: - Private
}
