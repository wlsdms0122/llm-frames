//
//  ManifestReader.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

import Foundation

// Reads a pack's `pack.json`.
struct ManifestReader: Sendable {
    // MARK: - Property
    private let checker = KeyChecker()

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    func manifest(
        from data: Data,
        file: String
    ) throws -> PackManifest {
        let place = Place(file: file, components: [])
        let value = try JSONReader(file: file).read(data)
        try checker.check(value, as: PackKeyTable.manifest, place: place)

        let manifest = value.objectValue ?? JSONObject()
        let engine = manifest["engine"]?.stringValue ?? ""
        guard let range = VersionRange(engine) else {
            throw PackError.invalidRange(place: place.appending(key: "engine"), range: engine)
        }

        return PackManifest(
            name: manifest["name"]?.stringValue,
            version: manifest["version"]?.stringValue,
            description: manifest["description"]?.stringValue,
            engine: range,
            requirements: try requirements(of: manifest, at: place.appending(key: "requires"))
        )
    }

    // MARK: - Private
    private func requirements(
        of manifest: JSONObject,
        at place: Place
    ) throws -> [PackRequirement] {
        let members = manifest["requires"]?.objectValue?.members ?? []

        return try members.map { member in
            let text = member.value.stringValue ?? ""
            guard let range = VersionRange(text) else {
                throw PackError.invalidRange(place: place.appending(key: member.key), range: text)
            }

            return PackRequirement(pack: member.key, range: range)
        }
    }
}
