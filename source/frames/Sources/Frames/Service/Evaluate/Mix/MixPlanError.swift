//
//  MixPlanError.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

enum MixPlanError: Error, Equatable, CustomStringConvertible, Sendable {
    case unreadableVersion(place: Place, kind: String, written: String, current: String)

    // MARK: - Property
    var description: String {
        switch self {
        case let .unreadableVersion(place, kind, written, current):
            "\(place) (\(kind)): the mix plan was written by frames \(JSONValue.string(written).written), and frames "
                + "\(current) reads only one written by frames \(current.split(separator: ".").prefix(1).joined()).0 up "
                + "to \(current.split(separator: ".").prefix(2).joined(separator: "."))"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
