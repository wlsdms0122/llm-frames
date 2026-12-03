//
//  VideoReader.swift
//  FramesAVFoundation
//
//  Created by JSilver on 11/16/26.
//

import AVFoundation
import CoreImage
import Foundation
import Frames

// A video file's first picture track, loaded once. `frames` holds the time each presented frame is presented at, in
// order, and frame i is `frames[i]`. `frameTimes` and `duration` are on the file's presentation timeline, which every
// track of the file shares. Its frames are read by a `PlayReader` for each play of it (FRAMES-21 Rules).
final class VideoReader: Sendable {
    // MARK: - Property
    let frames: [CMTime]
    let displaySize: Size
    let fps: Double
    let duration: Double
    let hasSound: Bool
    let hasAlpha: Bool
    let taggedColor: TaggedColor
    // How AVAssetReader gives the decoder the frames' samples (FRAMES-21 Rules).
    let decodedFormat: DecodedFormat

    var frameTimes: [Double] {
        frames.map(CMTimeGetSeconds)
    }

    // The grid of square pixels the stored picture is shown on before its turn, and the turn from the grid's pixels to
    // the displayed picture's, both with a top left origin.
    let grid: SquarePixelGrid
    let turn: CGAffineTransform

    // The size of the picture as the file stores it, the size of every buffer its reader gives.
    var storedSize: CGSize {
        grid.storedSize
    }

    // The map from the stored picture's pixels to the displayed picture's, both with a top left origin.
    var transform: CGAffineTransform {
        grid.transform.concatenating(turn)
    }

    private let asset: AVURLAsset
    // A track is only read once it is loaded, which AVFoundation allows from any thread.
    nonisolated(unsafe) private let track: AVAssetTrack

    // MARK: - Initializer
    // Nil for a file without a picture track.
    init?(path: String) throws {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let waiter = LoadWaiter(file: path)
        guard let track = try waiter.tracks(of: asset, type: .video).first else { return nil }
        let loaded = try Self.facts(of: track, in: asset, waiter: waiter, path: path)

        // The preferred transform turns the grid, and is moved so the turned picture starts at the origin, as a player
        // shows it.
        let turned = CGRect(origin: .zero, size: loaded.grid.size).applying(loaded.preferredTransform)
        self.asset = asset
        self.track = track
        self.grid = loaded.grid
        self.turn = loaded.preferredTransform.concatenating(
            CGAffineTransform(translationX: -turned.minX, y: -turned.minY)
        )
        self.displaySize = Size(width: turned.width.rounded(), height: turned.height.rounded())
        // The rate is stored as a 32-bit float, so it is read back in its shortest decimal form, 29.97 and not
        // 29.969999313354492, and then as the exact rate the encoder would write it at.
        let nominal = Double("\(loaded.nominalFrameRate)") ?? Double(loaded.nominalFrameRate)
        self.fps = FrameTiming(fps: nominal).rate
        self.hasSound = loaded.hasSound
        self.hasAlpha = loaded.hasAlpha
        self.taggedColor = loaded.taggedColor
        self.decodedFormat = loaded.decodedFormat
        self.frames = try Self.frames(of: track, in: asset, edits: loaded.edits, path: path)
        self.duration = CMTimeGetSeconds(loaded.duration)
    }

    // MARK: - Public
    // A buffer a `PlayReader` of the video gave as it is displayed, on the media pixel grid, with no colour matched:
    // its R'G'B', taken from its Y'CbCr by the formulas in double precision where it holds Y'CbCr, a value beyond the
    // nominal range kept.
    func image(of buffer: CVImageBuffer) -> CIImage {
        guard case let .yCbCr(layout) = decodedFormat else {
            return displayed(CIImage(cvImageBuffer: buffer, options: [.colorSpace: NSNull()]))
        }

        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let samples = layout.encodedSamples(of: buffer)

        return displayed(CIImage(
            bitmapData: samples.withUnsafeBufferPointer { Data(buffer: $0) },
            bytesPerRow: width * 4 * MemoryLayout<Float>.size,
            size: CGSize(width: width, height: height),
            format: .RGBAf,
            colorSpace: nil
        ))
    }

    // A buffer a `PlayReader` of the video gave as it is displayed, on the media pixel grid, tagged with the colour its
    // frame carries, which Core Image's colour management converts from.
    func taggedImage(of buffer: CVImageBuffer) -> CIImage {
        displayed(CIImage(cvImageBuffer: buffer))
    }

    // A reader open on the video's picture track from frame `index`, given its frames in `decodedFormat`.
    func frameReader(
        atFrame index: Int,
        path: String
    ) throws -> FrameReader {
        try FrameReader(
            asset: asset,
            track: track,
            pixelFormat: decodedFormat.pixelFormat,
            frames: frames,
            start: index,
            path: path
        )
    }

    // MARK: - Private
    private static func facts(
        of track: AVAssetTrack,
        in asset: AVAsset,
        waiter: LoadWaiter,
        path: String
    ) throws -> TrackFacts {
        let formats = try waiter.value(of: .formatDescriptions, key: "formatDescriptions", in: track)
        guard let format = formats.first else { throw DecoderError.unreadable(file: path) }
        let depth = CMFormatDescriptionGetExtension(
            format,
            extensionKey: kCMFormatDescriptionExtension_BitsPerComponent
        )
        let bitsPerComponent = depth as? Int ?? 8
        let hasAlpha = hasAlpha(format)
        let matrix = CMFormatDescriptionGetExtension(
            format,
            extensionKey: kCMFormatDescriptionExtension_YCbCrMatrix
        ) as? String
        let layout = YCbCrLayout(
            format: format,
            matrix: matrix.map { Int(CVYCbCrMatrixGetIntegerCodePointForString($0 as CFString)) },
            hasAlpha: hasAlpha
        )
        let segments = try waiter.value(of: .segments, key: "segments", in: track)

        return TrackFacts(
            grid: SquarePixelGrid(format: format),
            preferredTransform: try waiter.value(of: .preferredTransform, key: "preferredTransform", in: track),
            nominalFrameRate: try waiter.value(of: .nominalFrameRate, key: "nominalFrameRate", in: track),
            bitsPerComponent: bitsPerComponent,
            hasAlpha: hasAlpha,
            taggedColor: taggedColor(of: format, bitsPerComponent: bitsPerComponent),
            decodedFormat: layout.map(DecodedFormat.yCbCr) ?? .halfFloatRGBA,
            edits: segments.filter { !$0.isEmpty }.map(\.timeMapping),
            duration: try waiter.value(of: .duration, key: "duration", in: asset),
            hasSound: !(try waiter.tracks(of: asset, type: .audio)).isEmpty
        )
    }

    // The code points the format names, through the strings Core Video keeps them as, and the maximum luminance of
    // its mastering display: SMPTE ST 2086 metadata holds it in units of 0.0001 cd/m², a 32-bit number at byte 16.
    private static func taggedColor(
        of format: CMFormatDescription,
        bitsPerComponent: Int
    ) -> TaggedColor {
        let tag = { (key: CFString) in
            (CMFormatDescriptionGetExtension(format, extensionKey: key) as? String).map { $0 as CFString }
        }
        let volume = CMFormatDescriptionGetExtension(
            format,
            extensionKey: kCMFormatDescriptionExtension_MasteringDisplayColorVolume
        ) as? Data
        let peak = volume.flatMap { data -> Double? in
            guard data.count >= 20 else { return nil }
            let luminance = data[data.startIndex + 16..<data.startIndex + 20].reduce(0) { $0 << 8 | UInt32($1) }

            return Double(luminance) / 10_000
        }

        return TaggedColor(
            primaries: tag(kCMFormatDescriptionExtension_ColorPrimaries).map {
                Int(CVColorPrimariesGetIntegerCodePointForString($0))
            },
            transfer: tag(kCMFormatDescriptionExtension_TransferFunction).map {
                Int(CVTransferFunctionGetIntegerCodePointForString($0))
            },
            matrix: tag(kCMFormatDescriptionExtension_YCbCrMatrix).map {
                Int(CVYCbCrMatrixGetIntegerCodePointForString($0))
            },
            bitDepth: bitsPerComponent,
            masteringDisplayPeak: peak.flatMap { $0 > 0 ? $0 : nil }
        )
    }

    // A codec that carries alpha says so in its format: HEVC with alpha by its codec type, and ProRes 4444 and the
    // other RGB codecs by an alpha flag or a depth of 32 bits a pixel, where 24 has none.
    private static func hasAlpha(_ format: CMFormatDescription) -> Bool {
        let containsAlpha = CMFormatDescriptionGetExtension(
            format,
            extensionKey: kCMFormatDescriptionExtension_ContainsAlphaChannel
        )
        let depth = CMFormatDescriptionGetExtension(format, extensionKey: kCMFormatDescriptionExtension_Depth)

        return CMFormatDescriptionGetMediaSubType(format) == kCMVideoCodecType_HEVCWithAlpha
            || containsAlpha as? Bool == true
            || depth as? Int == 32
    }

    // The time each frame is presented at, read from the samples' times without decoding. An undecoded sample carries
    // its time before the edit list, so it is mapped through the edit that holds it, and one no edit holds is never
    // presented. Samples presented at one time to the microsecond are one frame, at the latest of their times, since no
    // media time shows the others (FRAMES-3).
    private static func frames(
        of track: AVAssetTrack,
        in asset: AVAsset,
        edits: [CMTimeMapping],
        path: String
    ) throws -> [CMTime] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw DecoderError.unreadable(file: path) }

        var frames: [CMTime] = []
        while let sample = output.copyNextSampleBuffer() {
            guard CMSampleBufferGetNumSamples(sample) > 0 else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample)
            if let edit = edits.first(where: { CMTimeRangeContainsTime($0.source, time: time) }) {
                frames.append(CMTimeMapTimeFromRangeToRange(time, fromRange: edit.source, toRange: edit.target))
            }
        }
        guard reader.status == .completed else { throw DecoderError.unreadable(file: path) }

        return frames.sorted { CMTimeCompare($0, $1) < 0 }.reduce(into: []) { presented, time in
            if let last = presented.last, CMTimeGetSeconds(last).timeTicks == CMTimeGetSeconds(time).timeTicks {
                presented.removeLast()
            }
            presented.append(time)
        }
    }

    // The stored picture taken onto the grid, then turned. The turn is written for a top left origin, and Core Image's
    // is at the bottom left, so it is applied between the flips of the grid's and the displayed picture.
    private func displayed(_ image: CIImage) -> CIImage {
        let gridFlip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: grid.size.height)
        let displayFlip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: displaySize.height)

        return grid.squared(image).transformed(by: gridFlip.concatenating(turn).concatenating(displayFlip))
    }
}
