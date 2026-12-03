//
//  FakeFrames.swift
//  TrackingTests
//
//  Created by JSilver on 11/28/26.
//

import CoreGraphics
import Foundation
@testable import Tracking

// A shell script that answers the two frames commands the tool runs, for a test of how the tool reads a medium
// through frames. `probe` prints the probe of a medium of `kind` with `probedTimes` as its frame times, lasting their
// count times the step between the first two. `extract <media> - ...` writes to standard output the picture stream of
// the frames whose times in `extractedTimes` lie in `[--from, --to)`, `pictures` as PAM images with those times, and
// with `failure` prints `frames: <failure>` on standard error and exits with 1 before it writes any. It ignores
// SIGPIPE, as extract does, and ends with 0 once a picture finds no reader. Each command's arguments are kept, each
// `extract` keeps the indices of the first and the last frame it wrote whole, which `extracts` gives, and each that
// exits leaves a line `ended` counts.
final class FakeFrames {
    // MARK: - Property
    let executable: String

    // The arguments of each command run, in turn, the command first.
    var commands: [[String]] {
        lines(of: "commands.txt").map { $0.split(separator: "\t").map(String.init) }
    }

    // The frames each `extract` that wrote any wrote whole, from the first index to the last, in turn.
    var extracts: [ClosedRange<Int>] {
        lines(of: "extracts.txt").compactMap { line in
            let bounds = line.split(separator: " ").compactMap { Int($0) }

            return bounds.count == 2 ? bounds[0]...bounds[1] : nil
        }
    }

    // The `extract` runs that have exited.
    var ended: Int {
        lines(of: "ended.txt").count
    }

    private let directory: TemporaryDirectory

    // MARK: - Initializer
    init(
        size: Size,
        probedTimes: [Double],
        extractedTimes: [Double]? = nil,
        pictures: [CGImage],
        kind: String = "video",
        failure: String? = nil
    ) throws {
        directory = try TemporaryDirectory()
        let url = directory.url
        let duration = Double(probedTimes.count) * (probedTimes.count > 1 ? probedTimes[1] - probedTimes[0] : 1)
        let probe = #"{"probe": "0.1.0", "kind": "\#(kind)", "size": [\#(size.width), \#(size.height)], "#
            + #""duration": \#(duration), "frames": [\#(probedTimes.map { "\($0)" }.joined(separator: ", "))]}"#
        try Data(probe.utf8).write(to: url.appendingPathComponent("probe.json"))
        let times = extractedTimes ?? probedTimes
        try Data(times.map { "\($0)\n" }.joined().utf8).write(to: url.appendingPathComponent("times.txt"))
        for (index, (picture, time)) in zip(pictures, times).enumerated() {
            try PAMImage(picture: picture, time: time).data.write(to: url.appendingPathComponent("frame-\(index).pam"))
        }
        if let failure {
            try Data("frames: \(failure)\n".utf8).write(to: url.appendingPathComponent("failure.txt"))
        }

        let script = url.appendingPathComponent("frames")
        try Data(Self.script(in: url.path).utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        executable = script.path
    }

    // MARK: - Public
    // A picture of one flat grey `level` from 0 to 255, in sRGB.
    static func flat(
        _ level: Int,
        size: Size
    ) -> CGImage {
        picture(size: size) { canvas in
            canvas.fill(red: Double(level), green: Double(level), blue: Double(level))
        }
    }

    // A picture that `draw` draws on a canvas, in sRGB.
    static func picture(
        size: Size,
        draw: (Canvas) -> Void
    ) -> CGImage {
        let context = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        draw(Canvas(context: context, size: size))

        return context.makeImage()!
    }

    // MARK: - Private
    // `extract <media> - ... --from <t> [--to <t>] ...`, the form the tool runs it in.
    private static func script(in directory: String) -> String {
        #"""
        #!/bin/sh
        trap '' PIPE
        state='\#(directory)'
        (IFS="$(printf '\t')"; echo "$*") >> "$state/commands.txt"
        command=$1
        shift
        case $command in
        probe)
            cat "$state/probe.json"
            ;;
        extract)
            if [ -f "$state/failure.txt" ]; then
                cat "$state/failure.txt" >&2
                echo ended >> "$state/ended.txt"
                exit 1
            fi
            from=0
            to=
            shift 2
            while [ $# -gt 0 ]; do
                case $1 in
                --from) from=$2; shift ;;
                --to) to=$2; shift ;;
                esac
                shift
            done
            index=0
            first=
            last=
            while read -r time; do
                if awk -v t="$time" -v from="$from" -v to="$to" \
                    'BEGIN { exit !(t + 0 >= from + 0 && (to == "" || t + 0 < to + 0)) }'; then
                    cat "$state/frame-$index.pam" 2> /dev/null || break
                    [ -n "$first" ] || first=$index
                    last=$index
                fi
                index=$((index + 1))
            done < "$state/times.txt"
            [ -z "$first" ] || echo "$first $last" >> "$state/extracts.txt"
            echo ended >> "$state/ended.txt"
            ;;
        *)
            echo "frames: unknown command $command" >&2
            exit 1
            ;;
        esac
        """#
    }

    private func lines(of name: String) -> [String] {
        let text = (try? String(contentsOf: directory.url.appendingPathComponent(name), encoding: .utf8)) ?? ""

        return text.split(separator: "\n").map(String.init)
    }
}
