// Reads the barcode recording.html draws on the right of each frame of a recording of it and prints one JSON line per
// frame: {"time", "offset", "phase"}, with offset and phase null where the bars and their complements disagree.
//
//   swiftc -O decode.swift -o decode
//   decode <recording> <top of the first bar> <center x>
import AVFoundation
import Foundation

let arguments = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: arguments[1]))
let top = Int(arguments[2])!
let centerX = Int(arguments[3])!
let track = try await asset.loadTracks(withMediaType: .video)[0]
let reader = try AVAssetReader(asset: asset)
let output = AVAssetReaderTrackOutput(
    track: track,
    outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
)
let provider = reader.outputProvider(for: output)
try reader.start()

func level(_ base: UnsafeMutablePointer<UInt8>, _ bytesPerRow: Int, _ y: Int) -> Double {
    var sum = 0.0
    for dy in -8...8 {
        for dx in -20...20 {
            let pixel = base + (y + dy) * bytesPerRow + (centerX + dx) * 4
            sum += (Double(pixel[0]) + Double(pixel[1]) + Double(pixel[2])) / 3
        }
    }

    return sum / Double(17 * 41)
}

while let ready = try await provider.next() {
    let time = ready.presentationTimeStamp.seconds
    ready.withUnsafeSampleBuffer { sample in
        guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let center = { (bar: Int) in top + 44 * bar + 20 }
        var value = 0
        var agree = level(base, bytesPerRow, center(0)) < 128
        for bit in 0..<18 {
            let one = level(base, bytesPerRow, center(1 + bit)) < 128
            let complement = level(base, bytesPerRow, center(19 + bit)) < 128
            agree = agree && one != complement
            value = value << 1 | (one ? 1 : 0)
        }
        CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
        let offset = agree ? "\(value >> 4)" : "null"
        let phase = agree ? "\(value & 15)" : "null"
        print("{\"time\": \(String(format: "%.6f", time)), \"offset\": \(offset), \"phase\": \(phase)}")
    }
}
