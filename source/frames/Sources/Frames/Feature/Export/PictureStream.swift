//
//  PictureStream.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

import Darwin
import Foundation

// Writes `extract`'s pictures to a file descriptor, standard output or a pipe, as a sequence of PAM images
// (FRAMES-23 The picture stream): each its header of size, layout, the time of its frame and the run's scale, then its
// pixels, with nothing between two images. Made, it has the process ignore SIGPIPE, so a write to a pipe whose reader
// has closed it fails with EPIPE, which ends the stream, and not by the signal, which would end the process.
package struct PictureStream: Sendable {
    // MARK: - Property
    private let descriptor: Int32
    private let writer = JSONWriter()

    // MARK: - Initializer
    package init(descriptor: Int32) {
        self.descriptor = descriptor
        signal(SIGPIPE, SIG_IGN)
    }

    // MARK: - Public
    // Writes one picture whole and gives true, or gives false once the reader has closed its end, after which nothing
    // more is written. Any other failure to write throws.
    package func write(
        _ picture: AnalysisPixels,
        time: Double,
        scale: Double
    ) throws -> Bool {
        let header = """
            P7
            WIDTH \(picture.width)
            HEIGHT \(picture.height)
            DEPTH 4
            MAXVAL 255
            TUPLTYPE RGB_ALPHA
            # time \(written(.time(time)))
            # scale \(written(.number(scale)))
            ENDHDR

            """

        return try write(Data(header.utf8)) && write(picture.bytes)
    }

    // MARK: - Private
    // A number as machine output writes it.
    private func written(_ number: JSONValue) -> String {
        String(writer.writeLine(number).dropLast())
    }

    // Writes all of `data`, a part at a time where the descriptor takes less, and gives false where the reader has
    // closed its end. A write broken off by a signal before it wrote anything is made again.
    private func write(_ data: Data) throws -> Bool {
        try data.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else { return true }

            var offset = 0
            while offset < buffer.count {
                let written = Darwin.write(descriptor, base + offset, buffer.count - offset)
                guard written < 0 else {
                    offset += written
                    continue
                }

                switch errno {
                case EINTR:
                    continue

                case EPIPE:
                    return false

                case let code:
                    throw ExportError.unwritableStream(reason: String(cString: strerror(code)))
                }
            }

            return true
        }
    }
}
