// Writes an H.264 mp4 whose frames are solid colours, each colour held for one second.
// swift colours.swift <out.mp4> <width> <height> <fps> <rrggbb> ...
import AVFoundation
import CoreVideo

let arguments = CommandLine.arguments
guard arguments.count >= 6, let width = Int(arguments[2]), let height = Int(arguments[3]), let fps = Int32(arguments[4]) else {
  FileHandle.standardError.write("usage: colours.swift <out.mp4> <width> <height> <fps> <rrggbb> ...\n".data(using: .utf8)!)
  exit(2)
}
let colours = arguments[5...].map { hex -> (UInt8, UInt8, UInt8) in
  let value = UInt32(hex, radix: 16)!
  return (UInt8(value >> 16 & 255), UInt8(value >> 8 & 255), UInt8(value & 255))
}
let url = URL(fileURLWithPath: arguments[1])
try? FileManager.default.removeItem(at: url)

let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
  AVVideoCodecKey: AVVideoCodecType.h264,
  AVVideoWidthKey: width,
  AVVideoHeightKey: height,
  AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_000_000, AVVideoMaxKeyFrameIntervalKey: Int(fps)],
])
input.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
  kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
  kCVPixelBufferWidthKey as String: width,
  kCVPixelBufferHeightKey as String: height,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)

for frame in 0..<(colours.count * Int(fps)) {
  while !input.isReadyForMoreMediaData { usleep(1000) }
  var buffer: CVPixelBuffer?
  CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
  let pixels = buffer!
  CVPixelBufferLockBaseAddress(pixels, [])
  let (red, green, blue) = colours[frame / Int(fps)]
  let stride = CVPixelBufferGetBytesPerRow(pixels)
  let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
  for y in 0..<height {
    for x in 0..<width {
      let at = y * stride + x * 4
      base[at] = blue
      base[at + 1] = green
      base[at + 2] = red
      base[at + 3] = 255
    }
  }
  CVPixelBufferUnlockBaseAddress(pixels, [])
  adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps))
}
input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
if writer.status != .completed {
  FileHandle.standardError.write("cannot write \(url.path): \(writer.error?.localizedDescription ?? "unknown")\n".data(using: .utf8)!)
  exit(1)
}
