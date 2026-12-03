//
//  PictureStreamReader.swift
//  ToolSupport
//
//  Created by JSilver on 11/28/26.
//

import Darwin
import Foundation

// Reads the pictures of frames' picture stream (FRAMES-23 The picture stream), PAM images one after another with
// nothing between them, from a file descriptor, one picture at a time. A header is read line by line, since its
// comment lines may stand on any line between `P7` and `ENDHDR`, and of its comments only `# time <t>` and
// `# scale <s>` are read, which every picture of the stream carries. A picture whose layout is not the stream's, 8-bit
// RGB with alpha, stops.
public final class PictureStreamReader {
    // MARK: - Property
    private static let readLength = 65_536
    // A header line of the stream is a few dozen bytes, so a longer one is not a header.
    private static let longestLine = 1_024
    private static let timeComment = "# time "
    private static let scaleComment = "# scale "

    private let descriptor: Int32
    // The bytes read from the descriptor and not yet taken, from `start`.
    private var buffer: [UInt8] = []
    private var start = 0

    // MARK: - Initializer
    public init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    // MARK: - Public
    // The next picture, or nil where the stream ends after the last one.
    public func next() throws -> StreamPicture? {
        guard let first = try line() else { return nil }
        guard first == "P7" else { throw malformed("a picture begins with \(first.debugDescription), not P7") }

        var fields: [String: String] = [:]
        var time: Double?
        var scale: Double?
        while true {
            guard let line = try line() else { throw malformed("a header that ends before ENDHDR") }
            if line == "ENDHDR" { break }
            guard !line.hasPrefix("#") else {
                if line.hasPrefix(Self.timeComment) {
                    time = Double(line.dropFirst(Self.timeComment.count))
                }
                if line.hasPrefix(Self.scaleComment) {
                    scale = Double(line.dropFirst(Self.scaleComment.count))
                }
                continue
            }

            let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { throw malformed("the header line \(line.debugDescription) has no value") }
            fields[parts[0]] = parts[1]
        }

        guard
            let width = fields["WIDTH"].flatMap({ Int($0) }),
            let height = fields["HEIGHT"].flatMap({ Int($0) }),
            width > 0,
            height > 0
        else {
            throw malformed("a picture without a width and a height above 0")
        }
        guard fields["DEPTH"] == "4", fields["MAXVAL"] == "255", fields["TUPLTYPE"] == "RGB_ALPHA" else {
            throw malformed("a picture that is not DEPTH 4, MAXVAL 255 and TUPLTYPE RGB_ALPHA")
        }
        guard let time else { throw malformed("a picture without its # time") }
        guard let scale, scale > 0 else { throw malformed("a picture without its # scale above 0") }

        return StreamPicture(
            width: width,
            height: height,
            time: time,
            scale: scale,
            pixels: try bytes(width * height * 4)
        )
    }

    // MARK: - Private
    // The next line without its line feed, nil where the stream has ended before it.
    private func line() throws -> String? {
        while true {
            if let end = buffer[start...].firstIndex(of: 0x0A) {
                let line = String(decoding: buffer[start..<end], as: UTF8.self)
                start = end + 1

                return line
            }
            guard buffer.count - start <= Self.longestLine else {
                throw malformed("a header line of over \(Self.longestLine) bytes")
            }
            guard try fill() else {
                guard start == buffer.count else { throw malformed("a header line that ends before its line feed") }

                return nil
            }
        }
    }

    // The next `count` bytes.
    private func bytes(_ count: Int) throws -> Data {
        var data = Data(count: count)
        let buffered = min(count, buffer.count - start)
        data.replaceSubrange(0..<buffered, with: buffer[start..<(start + buffered)])
        start += buffered

        var filled = buffered
        while filled < count {
            let read = data.withUnsafeMutableBytes { data in
                Darwin.read(descriptor, data.baseAddress! + filled, count - filled)
            }
            guard read >= 0 else {
                if errno == EINTR { continue }
                throw unreadable()
            }
            guard read > 0 else { throw malformed("the stream ends inside the pixels of a picture") }
            filled += read
        }

        return data
    }

    // Reads more of the stream after the bytes not yet taken, and gives false where it has ended.
    private func fill() throws -> Bool {
        buffer.removeFirst(start)
        start = 0

        var chunk = [UInt8](repeating: 0, count: Self.readLength)
        while true {
            let read = chunk.withUnsafeMutableBytes { chunk in
                Darwin.read(descriptor, chunk.baseAddress!, Self.readLength)
            }
            guard read >= 0 else {
                if errno == EINTR { continue }
                throw unreadable()
            }
            buffer += chunk[0..<read]

            return read > 0
        }
    }

    private func malformed(_ reason: String) -> FramesError {
        .malformedStream(reason: reason)
    }

    private func unreadable() -> FramesError {
        .unreadableStream(reason: String(cString: strerror(errno)))
    }
}
