//
//  TrackCommand.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import ToolSupport

// The tool `tracking/track`: tracks an area or a quadrilateral on the frame at a media time backwards and forwards,
// and prints on standard output the motion data a clip's `motion` takes, or with `--print report` that motion data
// with the confidence of each frame and the runs of frames below `--min-confidence`, and nothing else. Where frames
// tracked lie below it, a line after `tracking/track: ` on standard error names their runs, and where tracking ends in
// a direction before the frames asked do, a line names the frame it stopped at and why. A reason it cannot go on is
// printed on standard error after `tracking/track: `, with exit code 1. It reads the medium through the frames
// `FRAMES_EXECUTABLE` names, its pictures from frames' picture stream.
struct TrackCommand: Sendable {
    // MARK: - Property
    static let name = "tracking/track"
    static let synopsis = "<video | image sequence> [--fps <rate>] --at <t> (--area <area> | --quad <quad>) [--to <t>] "
        + "[--color-space <name>] [--tracker point|planar] [--min-confidence <c>] [--below-confidence continue|stop] "
        + "[--print motion|report]"
    static let summary = "Tracks an area or a quadrilateral on the frame at a media time backwards and forwards with "
        + "the point or the planar tracker, and prints as JSON the motion data a clip's motion takes: its "
        + "position, scale and rotation on every frame tracked, and with the planar tracker its quadrilateral."

    private static let help = "--help"

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // The exit code.
    func run(
        _ arguments: [String],
        environment: [String: String]
    ) -> Int32 {
        guard !arguments.contains(Self.help) else {
            write(usage, to: .standardOutput)
            return 0
        }

        do {
            let options = try TrackOptions(arguments)
            guard let executable = environment[FramesRunner.executableVariable], !executable.isEmpty else {
                throw TrackError.framesUnset
            }

            let runner = FramesRunner(executable: executable, globalOptions: options.globalArguments)
            let reporter = TrackReporter(reader: FramesMediaReader(runner: runner))
            let report = try reporter.report(
                of: options.media,
                fps: options.fps,
                target: options.target,
                at: options.time,
                to: options.end,
                colorSpace: options.colorSpace,
                tracker: options.tracker,
                minimumConfidence: options.minimumConfidence,
                belowConfidence: options.belowConfidence
            )
            write(JSONWriter().write(report.printed(as: options.printed)), to: .standardOutput)
            if !report.lowConfidence.isEmpty {
                let line = lowConfidence(of: report.lowConfidence, below: options.minimumConfidence)
                write("\(Self.name): \(line)\n", to: .standardError)
            }
            for end in report.ends {
                write("\(Self.name): \(stop(at: end, below: options.minimumConfidence))\n", to: .standardError)
            }

            return 0
        } catch {
            let reason = (error as? FramesError).map { TrackError($0) as any Error } ?? error
            write("\(Self.name): \(reason)\n", to: .standardError)

            return 1
        }
    }

    // MARK: - Private
    // The line that names the runs of frames tracked below `minimum`, after the tool's name.
    private func lowConfidence(
        of runs: [ClosedRange<Double>],
        below minimum: Double
    ) -> String {
        let writer = JSONWriter()
        let spans = runs.map { run in
            run.lowerBound == run.upperBound
                ? "at \(writer.number(run.lowerBound.roundedTime))"
                : "from \(writer.number(run.lowerBound.roundedTime)) to \(writer.number(run.upperBound.roundedTime))"
        }

        return "the target was tracked with a confidence below \(writer.number(minimum)) "
            + spans.joined(separator: " and ") + ", where it may lie off the target"
    }

    // The line that names the frame tracking stopped at in a direction and why, after the tool's name.
    private func stop(
        at end: TrackEnd,
        below minimum: Double
    ) -> String {
        let writer = JSONWriter()
        let reason = switch end.reason {
        case .lost:
            "where the target was lost"

        case .belowConfidence:
            "where its confidence fell below \(writer.number(minimum))"
        }

        return "the tracking stopped at \(writer.number(end.time.roundedTime)), \(reason)"
    }

    private var usage: String {
        let width = TrackOptions.rules.map { "\($0.name) \($0.value)".count }.max() ?? 0
        let lines = TrackOptions.rules.map { rule in
            let option = "\(rule.name) \(rule.value)"

            return "  " + option + String(repeating: " ", count: width - option.count + 2) + rule.help
        }

        return "frames \(Self.name) \(Self.synopsis)\n\n\(Self.summary)\n\n" + lines.joined(separator: "\n") + "\n"
    }

    private func write(
        _ text: String,
        to handle: FileHandle
    ) {
        handle.write(Data(text.utf8))
    }
}
