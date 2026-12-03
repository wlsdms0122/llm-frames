//
//  PrintedForm.swift
//  Tracking
//
//  Created by JSilver on 12/3/26.
//

// What `--print` names the tool prints: `motion`, the motion data a clip's `motion` takes as it is printed, or
// `report`, that motion data with the confidence of each frame tracked and the runs of frames tracked below the least
// asked, for a program that runs the tool.
enum PrintedForm: String, CaseIterable, Sendable {
    case motion
    case report

    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
