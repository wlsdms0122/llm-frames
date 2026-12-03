//
//  FrameReader.swift
//  FramesAVFoundation
//
//  Created by JSilver on 11/16/26.
//

import AVFoundation
import CoreVideo

// An AVAssetReader open on a video's picture track from one of its frames, read forward: it stands at the frame it
// read last, holds that frame's decoded picture, and keeps the sample it read past it for the next frame. Not thread
// safe; its play reader holds it under a lock.
final class FrameReader {
    // MARK: - Property
    // The frame the reader stands at and its decoded picture, none before a frame is read.
    private(set) var frame: (index: Int, picture: CVImageBuffer)?
    // The samples decoded since the reader was opened, those read past on the way to a later frame included.
    private(set) var decoded = 0

    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    // The time each frame of the video is presented at, frame i at `frames[i]`.
    private let frames: [CMTime]
    private var pending: CMSampleBuffer?
    // The time the last decoded picture is presented at.
    private var pictureTime = CMTime.negativeInfinity

    // MARK: - Initializer
    init(
        asset: AVAsset,
        track: AVAssetTrack,
        pixelFormat: OSType,
        frames: [CMTime],
        start index: Int,
        path: String
    ) throws {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        reader.timeRange = CMTimeRange(start: frames[index], duration: .positiveInfinity)
        guard reader.startReading() else { throw DecoderError.unreadable(file: path) }

        self.reader = reader
        self.output = output
        self.frames = frames
    }

    deinit {
        reader.cancelReading()
    }

    // MARK: - Public
    // Reads forward to frame `index`, at or after the frame read last, and gives its picture: the last decoded one
    // presented at or before the frame's time and after the time of the frame before it. A frame the reader gives no
    // such picture for, as AVAssetReader can skip one with no error while another process holds readers, fails to
    // decode like a frame whose decoding errs (FRAMES-21 Rules).
    func read(
        frame index: Int,
        path: String
    ) throws -> CVImageBuffer {
        let time = frames[index]
        var picture = frame?.picture
        while let sample = pending ?? output.copyNextSampleBuffer() {
            pending = nil
            let presented = CMSampleBufferGetPresentationTimeStamp(sample)
            guard CMTimeCompare(presented, time) <= 0 else {
                pending = sample
                break
            }
            decoded += 1
            if let image = CMSampleBufferGetImageBuffer(sample) {
                picture = image
                pictureTime = presented
            }
        }
        let earlier = index > 0 ? frames[index - 1] : .negativeInfinity
        guard reader.status != .failed, let picture, CMTimeCompare(pictureTime, earlier) > 0 else {
            throw DecoderError.unreadable(file: path)
        }
        frame = (index, picture)

        return picture
    }

    // MARK: - Private
}
