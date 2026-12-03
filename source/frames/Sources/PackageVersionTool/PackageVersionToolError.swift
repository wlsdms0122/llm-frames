//
//  PackageVersionToolError.swift
//  PackageVersionTool
//
//  Created by JSilver on 12/2/26.
//

enum PackageVersionToolError: Error, CustomStringConvertible {
    case undeclaredVersion
    case unreadableVersion(String)

    // MARK: - Property
    var description: String {
        switch self {
        case .undeclaredVersion:
            "[package] version is missing"

        case let .unreadableVersion(version):
            "[package] version '\(version)' is not a quoted major.minor.patch"
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
