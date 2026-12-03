//
//  MovieRetimer.swift
//  FramesTestMedia
//
//  Created by JSilver on 12/4/26.
//

import AVFoundation
import Foundation

// Copies the video track of a movie written without B-frames, with no decoding, into a .mov that presents sample
// `sample`, counted from 0 in decode order, at the presentation time of the sample before it, its decode time its own
// presentation time, so the two samples are presented at one time.
package struct MovieRetimer {
    // MARK: - Property
    private let sample: Int

    // MARK: - Initializer
    package init(presentingSample sample: Int) {
        self.sample = sample
    }

    // MARK: - Public
    package func retime(
        _ source: String,
        to path: String
    ) async throws {
        let asset = AVURLAsset(url: URL(fileURLWithPath: source))
        guard
            let track = try await asset.loadTracks(withMediaType: .video).first,
            let format = try await track.load(.formatDescriptions).first
        else {
            throw TestMediaError.unreadable(source)
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? TestMediaError.unreadable(source) }
        let writer = try AVAssetWriter(outputURL: URL(fileURLWithPath: path), fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: format)
        input.mediaTimeScale = try await track.load(.naturalTimeScale)
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? TestMediaError.unwritable(path) }
        writer.startSession(atSourceTime: .zero)

        var index = 0
        var previous = CMTime.zero
        while let buffer = output.copyNextSampleBuffer() {
            guard CMSampleBufferGetNumSamples(buffer) > 0 else { continue }
            var timing = CMSampleTimingInfo()
            CMSampleBufferGetSampleTimingInfo(buffer, at: 0, timingInfoOut: &timing)
            let presented = timing.presentationTimeStamp
            if index == sample {
                timing.decodeTimeStamp = presented
                timing.presentationTimeStamp = previous
            }
            previous = presented
            index += 1

            var retimed: CMSampleBuffer?
            CMSampleBufferCreateCopyWithNewTiming(
                allocator: nil,
                sampleBuffer: buffer,
                sampleTimingEntryCount: 1,
                sampleTimingArray: &timing,
                sampleBufferOut: &retimed
            )
            guard let retimed else { throw TestMediaError.unwritable(path) }
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(1))
            }
            guard input.append(retimed) else { throw writer.error ?? TestMediaError.unwritable(path) }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? TestMediaError.unwritable(path) }
    }

    // MARK: - Private
}
