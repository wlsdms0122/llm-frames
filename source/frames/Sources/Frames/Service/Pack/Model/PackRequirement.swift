//
//  PackRequirement.swift
//  Frames
//
//  Created by JSilver on 11/30/26.
//

// A pack that another pack is written for, as its `pack.json` writes it in `requires`: the directory that pack is in
// and the range its version lies in.
package struct PackRequirement: Equatable, Sendable {
    // MARK: - Property
    package let pack: String
    package let range: VersionRange

    // MARK: - Initializer
    init(
        pack: String,
        range: VersionRange
    ) {
        self.pack = pack
        self.range = range
    }

    // MARK: - Public
    // MARK: - Private
}
