//
//  MovieWriter.swift
//  FramesTestMedia
//
//  Created by JSilver on 11/16/26.
//

import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import Frames

// Writes an H.264 video tagged BT.709 primaries and the sRGB transfer, whose frame i is written at `frameTimes[i]`
// (in multiples of 1/`timescale` second) and drawn by a test in display pixels. `size` is the stored picture, which
// `transform` turns for display. With `sound` it also holds an AAC track of a 440 Hz tone over the whole video.
// The writer's session runs from `start` to `end`, so frames written before `start` are held but never presented.
// `reordersFrames` lets the encoder write B-frames. A `delay` above 0 gives a movie whose edit list shows nothing for
// that long before the video, its samples in a file beside it. `keyFrameInterval` caps the frames between sync samples.
// `pixelAspectRatio`, horizontal spacing to vertical, and `cleanAperture`, an aperture of that size centred on the
// stored picture, are written in the video's format and not drawn by: a test draws such a frame in stored pixels.
package struct MovieWriter {
    // MARK: - Property
    private let size: Size
    private let frameTimes: [Double]
    private let timescale: Int32
    private let start: Double
    private let end: Double
    private let transform: CGAffineTransform
    private let sound: Bool
    private let reordersFrames: Bool
    private let delay: Double
    private let keyFrameInterval: Int?
    private let pixelAspectRatio: (horizontal: Int, vertical: Int)
    // Nil writes no clean aperture, which shows the whole stored picture.
    private let cleanAperture: Size?

    package var displaySize: Size {
        let turned = CGRect(x: 0, y: 0, width: size.width, height: size.height).applying(transform)

        return Size(width: turned.width, height: turned.height)
    }

    private var outputSettings: [String: Any] {
        var settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: kCVImageBufferTransferFunction_sRGB as String,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: compressionProperties
        ]
        if pixelAspectRatio != (1, 1) {
            settings[AVVideoPixelAspectRatioKey] = [
                AVVideoPixelAspectRatioHorizontalSpacingKey: pixelAspectRatio.horizontal,
                AVVideoPixelAspectRatioVerticalSpacingKey: pixelAspectRatio.vertical
            ]
        }
        if let cleanAperture {
            settings[AVVideoCleanApertureKey] = [
                AVVideoCleanApertureWidthKey: Int(cleanAperture.width),
                AVVideoCleanApertureHeightKey: Int(cleanAperture.height),
                AVVideoCleanApertureHorizontalOffsetKey: 0,
                AVVideoCleanApertureVerticalOffsetKey: 0
            ]
        }

        return settings
    }

    private var compressionProperties: [String: Any] {
        var properties: [String: Any] = [AVVideoAllowFrameReorderingKey: reordersFrames]
        if let keyFrameInterval {
            properties[AVVideoMaxKeyFrameIntervalKey] = keyFrameInterval
        }

        return properties
    }

    // MARK: - Initializer
    package init(
        size: Size,
        frameTimes: [Double],
        timescale: Int32 = 600,
        start: Double = 0,
        end: Double,
        transform: CGAffineTransform = .identity,
        sound: Bool = false,
        reordersFrames: Bool = true,
        delay: Double = 0,
        keyFrameInterval: Int? = nil,
        pixelAspectRatio: (horizontal: Int, vertical: Int) = (1, 1),
        cleanAperture: Size? = nil
    ) {
        self.size = size
        self.frameTimes = frameTimes
        self.timescale = timescale
        self.start = start
        self.end = end
        self.transform = transform
        self.sound = sound
        self.reordersFrames = reordersFrames
        self.delay = delay
        self.keyFrameInterval = keyFrameInterval
        self.pixelAspectRatio = pixelAspectRatio
        self.cleanAperture = cleanAperture
    }

    // MARK: - Public
    package func write(
        to path: String,
        drawing: (Canvas, Int) -> Void
    ) async throws {
        let samples = delay > 0 ? (path as NSString).deletingPathExtension + "-samples.mov" : path
        let url = URL(fileURLWithPath: samples)
        let writer = try AVAssetWriter(outputURL: url, fileType: url.pathExtension == "mp4" ? .mp4 : .mov)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        video.transform = transform
        video.mediaTimeScale = timescale
        video.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height)
        ])
        writer.add(video)
        let audio = sound ? AVAssetWriterInput(mediaType: .audio, outputSettings: SoundWriter.outputSettings) : nil
        if let audio {
            audio.expectsMediaDataInRealTime = false
            writer.add(audio)
        }
        guard writer.startWriting() else { throw writer.error ?? TestMediaError.unwritable(path) }
        writer.startSession(atSourceTime: mediaTime(start))

        do {
            // Sound goes in beside each frame, so the writer can interleave the two.
            for (index, time) in frameTimes.enumerated() {
                try await wait(for: video, of: writer, path: path)
                let buffer = try pixelBuffer(from: adaptor, path: path) { canvas in drawing(canvas, index) }
                guard adaptor.append(buffer, withPresentationTime: mediaTime(time)) else {
                    throw writer.error ?? TestMediaError.unwritable(path)
                }

                if let audio {
                    let next = index + 1 < frameTimes.count ? frameTimes[index + 1] : end
                    try await wait(for: audio, of: writer, path: path)
                    guard audio.append(try SoundWriter(end: end).tone(from: time, to: next, path: path)) else {
                        throw writer.error ?? TestMediaError.unwritable(path)
                    }
                }
            }
        } catch {
            writer.cancelWriting()
            throw error
        }
        video.markAsFinished()
        audio?.markAsFinished()
        writer.endSession(atSourceTime: mediaTime(end))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? TestMediaError.unwritable(path) }
        guard delay > 0 else { return }

        let movie = AVMutableMovie(url: url)
        movie.insertEmptyTimeRange(CMTimeRange(start: .zero, duration: mediaTime(delay)))
        try movie.writeHeader(to: URL(fileURLWithPath: path), fileType: .mov, options: [])
    }

    // MARK: - Private
    private func mediaTime(_ seconds: Double) -> CMTime {
        CMTime(value: CMTimeValue((seconds * Double(timescale)).rounded()), timescale: timescale)
    }

    // Waits until `input` takes more data. A writer that has stopped writing is an error:
    // the pixel buffer pool of a writer that has failed is not to be drawn from.
    private func wait(
        for input: AVAssetWriterInput,
        of writer: AVAssetWriter,
        path: String
    ) async throws {
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing else {
                throw writer.error ?? TestMediaError.unwritable(path)
            }

            try await Task.sleep(nanoseconds: 1_000_000)
        }
        guard writer.status == .writing else { throw writer.error ?? TestMediaError.unwritable(path) }
    }

    // A frame drawn in display pixels: the context is turned by the inverse of `transform`, between the flips from a
    // top left origin to Core Graphics' bottom left one in each picture.
    private func pixelBuffer(
        from adaptor: AVAssetWriterInputPixelBufferAdaptor,
        path: String,
        drawing: (Canvas) -> Void
    ) throws -> CVPixelBuffer {
        var created: CVPixelBuffer?
        guard
            let pool = adaptor.pixelBufferPool,
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &created) == kCVReturnSuccess,
            let buffer = created
        else {
            throw TestMediaError.unwritable(path)
        }
        let colour = [
            kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2,
            kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_sRGB,
            kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2
        ]
        for (key, value) in colour {
            CVBufferSetAttachment(buffer, key, value, .shouldPropagate)
        }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard
            let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer),
                width: Int(size.width),
                height: Int(size.height),
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            )
        else {
            throw TestMediaError.unwritable(path)
        }
        let display = displaySize
        let displayFlip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: display.height)
        let storedFlip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)
        context.concatenate(displayFlip.concatenating(normalised(transform).inverted()).concatenating(storedFlip))
        drawing(Canvas(context: context, size: display))

        return buffer
    }

    // `transform` moved so the turned picture starts at the origin, as a player shows it.
    private func normalised(_ transform: CGAffineTransform) -> CGAffineTransform {
        let turned = CGRect(x: 0, y: 0, width: size.width, height: size.height).applying(transform)

        return transform.concatenating(CGAffineTransform(translationX: -turned.minX, y: -turned.minY))
    }
}
