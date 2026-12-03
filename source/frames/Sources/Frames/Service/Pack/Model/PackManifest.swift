//
//  PackManifest.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// What a pack's `pack.json` says: what the pack calls itself, its version and description, for `frames packs` to
// show, the range of frames versions it is written for, and the packs it is written for, in the order written. The
// name is not which pack it is: that is the directory it is in.
package struct PackManifest: Equatable, Sendable {
    // MARK: - Property
    package let name: String?
    package let version: String?
    package let description: String?
    let engine: VersionRange
    package let requirements: [PackRequirement]

    // MARK: - Initializer
    init(
        name: String?,
        version: String?,
        description: String?,
        engine: VersionRange,
        requirements: [PackRequirement]
    ) {
        self.name = name
        self.version = version
        self.description = description
        self.engine = engine
        self.requirements = requirements
    }

    // MARK: - Public
    // MARK: - Private
}
