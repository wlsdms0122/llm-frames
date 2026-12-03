//
//  BelowConfidenceAction.swift
//  Tracking
//
//  Created by JSilver on 12/3/26.
//

// What tracking does on a frame whose confidence lies below the least asked: `continue` keeps the frame and goes on,
// and `stop` loses the target there, which ends that direction.
enum BelowConfidenceAction: String, CaseIterable, Sendable {
    case `continue`
    case stop

    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
