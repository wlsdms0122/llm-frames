//
//  TrackReport+Printed.swift
//  Tracking
//
//  Created by JSilver on 12/3/26.
//

import ToolSupport

// The report as the tool prints it in each form: the motion data, or `{motion, confidence, lowConfidence}`, the motion
// data, each sample's confidence in the order of its samples, written to the thousandth, and the runs of frames whose
// confidence lies below the least asked, each `[first, last]` in media seconds written to the microsecond.
extension TrackReport {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func printed(as form: PrintedForm) -> JSONValue {
        switch form {
        case .motion:
            motionData

        case .report:
            .object(JSONObject(members: [
                JSONMember(key: "motion", value: motionData),
                JSONMember(
                    key: "confidence",
                    value: .array(confidences.map { .number(($0 * 1000).rounded() / 1000) })
                ),
                JSONMember(
                    key: "lowConfidence",
                    value: .array(
                        lowConfidence.map { run in .array([.measure(run.lowerBound), .measure(run.upperBound)]) }
                    )
                )
            ]))
        }
    }

    // MARK: - Private
}
