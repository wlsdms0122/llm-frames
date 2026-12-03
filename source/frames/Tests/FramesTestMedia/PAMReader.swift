//
//  PAMReader.swift
//  FramesTestMedia
//
//  Created by JSilver on 11/28/26.
//

import Darwin
import Foundation

// Reads the images of a PAM stream (netpbm `P7`) from a file descriptor one at a time, a byte at a time for its header
// and whole for its raster, so a test reads a pipe as a program would and stops where it likes. A header is `P7`, then
// lines of a keyword and its value or comments beginning with `#`, until `ENDHDR`, and the raster width × height ×
// depth samples of one byte each for a MAXVAL under 256.
package final class PAMReader {
    // MARK: - Property
    private let descriptor: Int32

    // MARK: - Initializer
    package init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    // MARK: - Public
    // The images of a whole file in order.
    package static func images(at path: String) throws -> [PAMImage] {
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? handle.close() }

        let reader = PAMReader(descriptor: handle.fileDescriptor)
        var images: [PAMImage] = []
        while let image = try reader.next() {
            images.append(image)
        }

        return images
    }

    // The next image, nil at the end of the stream before an image begins.
    package func next() throws -> PAMImage? {
        guard let magic = try line() else { return nil }
        guard magic == "P7" else { throw PAMError.malformed("the image begins with \"\(magic)\", not P7") }

        var values: [String: String] = [:]
        var comments: [String] = []
        while true {
            guard let line = try line() else { throw PAMError.malformed("the stream ends in a header") }
            guard line != "ENDHDR" else { break }

            if line.hasPrefix("#") {
                comments.append(String(line.dropFirst(line.hasPrefix("# ") ? 2 : 1)))
                continue
            }
            let tokens = line.split(separator: " ", maxSplits: 1).map(String.init)
            guard tokens.count == 2 else { throw PAMError.malformed("the header line \"\(line)\" has no value") }
            values[tokens[0]] = tokens[1]
        }

        guard
            let width = values["WIDTH"].flatMap(Int.init),
            let height = values["HEIGHT"].flatMap(Int.init),
            let depth = values["DEPTH"].flatMap(Int.init),
            let maxValue = values["MAXVAL"].flatMap(Int.init),
            maxValue < 256
        else {
            throw PAMError.malformed("the header \(values) lacks a size, a depth or a MAXVAL under 256")
        }
        let pixels = try bytes(width * height * depth)

        return PAMImage(
            width: width,
            height: height,
            depth: depth,
            maxValue: maxValue,
            tupleType: values["TUPLTYPE"] ?? "",
            comments: comments,
            pixels: pixels
        )
    }

    // MARK: - Private
    // The next line without its line feed, nil at the end of the stream before a byte of it.
    private func line() throws -> String? {
        var line = Data()
        var byte: UInt8 = 0
        while true {
            let count = read(descriptor, &byte, 1)
            guard count >= 0 else { throw PAMError.unreadable(errno) }
            guard count == 1 else {
                guard line.isEmpty else { throw PAMError.malformed("the stream ends in a line") }
                return nil
            }
            guard byte != 0x0A else { return String(decoding: line, as: UTF8.self) }

            line.append(byte)
        }
    }

    private func bytes(_ count: Int) throws -> Data {
        var data = Data(count: count)
        var offset = 0
        try data.withUnsafeMutableBytes { buffer in
            while offset < count {
                let read = Darwin.read(descriptor, buffer.baseAddress! + offset, count - offset)
                guard read >= 0 else { throw PAMError.unreadable(errno) }
                guard read > 0 else { throw PAMError.malformed("the stream ends \(count - offset) bytes into a raster") }

                offset += read
            }
        }

        return data
    }
}
