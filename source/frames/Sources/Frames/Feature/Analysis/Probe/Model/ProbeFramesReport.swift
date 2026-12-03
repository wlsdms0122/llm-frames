//
//  ProbeFramesReport.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// What `probe --frames` prints (FRAMES-23): the probe of a medium, and the media time of each of its frames in order,
// nil for a medium that has none, sound and a PDF of more than one page probed with no page named.
package struct ProbeFramesReport: Equatable, Sendable {
    // MARK: - Property
    package let probe: ProbeReport
    package let frameTimes: [Double]?

    // MARK: - Initializer
    init(
        probe: ProbeReport,
        frameTimes: [Double]?
    ) {
        self.probe = probe
        self.frameTimes = frameTimes
    }

    // MARK: - Public
    // MARK: - Private
}
