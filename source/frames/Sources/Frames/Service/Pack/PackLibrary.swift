//
//  PackLibrary.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

import Foundation

// Finds packs and the files they hold. Installed packs live in `installed`, and the packs that ship with frames in
// `shipped`, found as if installed.
package struct PackLibrary: Sendable {
    // MARK: - Property
    private let installed: URL
    private let shipped: URL
    private let reader = ManifestReader()

    // MARK: - Initializer
    init(
        installed: URL,
        shipped: URL
    ) {
        self.installed = installed
        self.shipped = shipped
    }

    // Installed packs live at `$FRAMES_HOME/packs`, and `FRAMES_HOME` defaults to `~/.config/frames`.
    package init(
        environment: [String: String],
        shipped: URL
    ) {
        let home = environment["FRAMES_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL(fileURLWithPath: environment["HOME"] ?? NSHomeDirectory(), isDirectory: true)
                .appendingPathComponent(".config", isDirectory: true)
                .appendingPathComponent("frames", isDirectory: true)
        self.init(installed: home.appendingPathComponent("packs", isDirectory: true), shipped: shipped)
    }

    // MARK: - Public
    // A pack is the directory it is in, whatever its manifest calls it. It is checked each time it is used, since what
    // is installed can change between uses.
    package func pack(named name: String) throws -> Pack? {
        guard let directory = try directory(ofPackNamed: name) else { return nil }

        return try pack(named: name, in: directory)
    }

    // The pack `directory` holds, under `name`, checked as a pack is when it is used: its manifest is read, this frames
    // lies in its `engine`, and each pack it requires is there at a version in the range it asks.
    package func pack(
        named name: String,
        in directory: URL
    ) throws -> Pack {
        let place = Place(file: directory.appendingPathComponent("pack.json").path, components: [])
        let manifest = try manifest(in: directory)
        guard let current = Version(FramesVersion.current), manifest.engine.contains(current) else {
            throw PackError.unsupportedEngine(
                place: place.appending(key: "engine"),
                pack: name,
                engine: manifest.engine.text,
                version: FramesVersion.current
            )
        }

        try manifest.requirements.forEach { requirement in
            let place = place.appending(key: "requires").appending(key: requirement.pack)
            guard let required = try self.directory(ofPackNamed: requirement.pack) else {
                throw PackError.missingRequirement(place: place, pack: name, requirement: requirement)
            }

            // The required pack's own requirements are checked when it is used, so two packs may require each other.
            guard let text = try self.manifest(in: required).version else {
                throw PackError.missingRequirementVersion(place: place, pack: name, requirement: requirement)
            }
            guard let version = Version(text) else {
                throw PackError.invalidRequirementVersion(place: place, pack: name, requirement: requirement, version: text)
            }
            guard requirement.range.contains(version) else {
                throw PackError.unsupportedRequirement(place: place, pack: name, requirement: requirement, version: text)
            }
        }

        return Pack(name: name, directory: directory, manifest: manifest)
    }

    // Installs a pack: copies its directory whole to where installed packs live, in the place of an installed pack of
    // its name, and gives the pack found there. Copying runs nothing from the pack. The copy is made beside the
    // installed packs under a hidden name, which no listing reads, and the installed pack is moved aside under
    // another before the copy takes its name, so the name holds the pack before whole or the new one whole, and the
    // pack before comes back where the copy cannot take its place.
    package func install(_ pack: Pack) throws -> Pack {
        let shippedDirectory = shipped.appendingPathComponent(pack.name, isDirectory: true)
        guard !isDirectory(shippedDirectory) else {
            throw PackError.shippedName(
                place: Place(file: pack.directory.appendingPathComponent("pack.json").path, components: []),
                name: pack.name
            )
        }

        let files = FileManager.default
        let destination = installed.appendingPathComponent(pack.name, isDirectory: true)
        let mark = UUID().uuidString
        let staged = installed.appendingPathComponent(".\(pack.name).\(mark).new", isDirectory: true)
        let replaced = installed.appendingPathComponent(".\(pack.name).\(mark).old", isDirectory: true)
        do {
            try files.createDirectory(at: installed, withIntermediateDirectories: true)
        } catch {
            throw PackError.unwritablePack(directory: destination.path)
        }
        do {
            try files.copyItem(at: pack.directory, to: staged)
        } catch {
            remove(staged)

            // The error of a copy names the file of the pack it stopped at and is the same whether that file could
            // not be read or its copy could not be written, so the file is asked.
            let file = (error as NSError).userInfo[NSFilePathErrorKey] as? String
            guard let file, !files.isReadableFile(atPath: file) else {
                throw PackError.unwritablePack(directory: destination.path)
            }

            throw PackError.unreadableFile(file: file)
        }

        let isReplacing = files.fileExists(atPath: destination.path)
        do {
            if isReplacing {
                try files.moveItem(at: destination, to: replaced)
            }
            try files.moveItem(at: staged, to: destination)
        } catch {
            if isReplacing, !files.fileExists(atPath: destination.path) {
                try? files.moveItem(at: replaced, to: destination)
            }
            remove(staged)
            throw PackError.unwritablePack(directory: destination.path)
        }
        remove(replaced)

        return Pack(name: pack.name, directory: destination, manifest: pack.manifest)
    }

    // Every shipped and installed pack, in name order, each checked as it is when it is used.
    package func packs() throws -> [Pack] {
        let names = Set(try entries(in: installed) + entries(in: shipped))

        return try names.sorted().compactMap { try pack(named: $0) }
    }

    // The names of the packs there are, shipped and installed, in name order: the directories they are in, none of
    // them read.
    package func packNames() throws -> [String] {
        let directories = try entries(in: installed).filter { isDirectory(installed.appendingPathComponent($0)) }
            + entries(in: shipped).filter { isDirectory(shipped.appendingPathComponent($0)) }

        return Set(directories).sorted()
    }

    // The names of `kind` the pack `pack` holds, as `<pack>/<name>`, in name order, or nil where no pack has that name.
    package func names(
        of kind: ReferenceKind,
        inPack pack: String
    ) throws -> [String]? {
        try self.pack(named: pack).map { pack in try names(of: kind, in: pack).map { "\(pack.name)/\($0)" } }
    }

    // The `<name>`s of `kind` a pack holds, in name order, from its folder's listing alone. A tool is a directory, so a
    // file in `tools/` is none.
    func names(
        of kind: ReferenceKind,
        in pack: Pack
    ) throws -> [String] {
        let folder = pack.directory.appendingPathComponent(kind.folder, isDirectory: true)

        return try names(in: folder, pathExtension: kind.pathExtension).filter { name in
            kind != .tool || isDirectory(folder.appendingPathComponent(name, isDirectory: true))
        }
    }

    // The stop for `name`, which finds nothing of `kind`, with what the packs that are there say about it.
    package func unknown(
        _ kind: ReferenceKind,
        named name: String
    ) throws -> UnknownReference {
        try UnknownReference(kind: kind, name: name, packs: packNames) { kind, pack in try names(of: kind, inPack: pack) }
    }

    // The stop for `name`, which finds no pack, with the packs that are there.
    package func unknown(packNamed name: String) throws -> UnknownPack {
        UnknownPack(name: name, packs: try packNames())
    }

    // What one of a pack's folders holds, by the names `<pack>/<name>` gives them, in name order. Where its kind of
    // file takes `pathExtension`, the name leaves it out and a file without it is not of that kind.
    package func names(
        in folder: String,
        of pack: Pack,
        pathExtension: String?
    ) throws -> [String] {
        try names(in: pack.directory.appendingPathComponent(folder, isDirectory: true), pathExtension: pathExtension)
    }

    // The names of the files in `directory` that end in `pathExtension`, without it, in name order.
    func names(
        in directory: URL,
        pathExtension: String?
    ) throws -> [String] {
        try entries(in: directory).compactMap { entry in
            guard let pathExtension else { return entry }

            let url = URL(fileURLWithPath: entry)
            guard url.pathExtension == pathExtension else { return nil }

            return url.deletingPathExtension().lastPathComponent
        }
    }

    // The file a reference names: a path as it is, and `<pack>/<name>` in a folder of its pack, with the extension
    // its kind of file takes. A pack that is not there holds nothing.
    package func file(
        of reference: PackReference,
        in folder: String,
        pathExtension: String?
    ) throws -> URL? {
        switch reference {
        case let .path(path):
            return URL(fileURLWithPath: path)

        case let .pack(name, file):
            guard let pack = try pack(named: name) else { return nil }

            let url = pack.directory.appendingPathComponent(folder, isDirectory: true).appendingPathComponent(file)
            return pathExtension.map { url.appendingPathExtension($0) } ?? url
        }
    }

    // The font files in a pack's `fonts/`, in name order, so the face a family is found in does not depend on the
    // order a directory lists them. A pack that is not there, or has no fonts, carries none, and a `fonts/` that is
    // there but cannot be read stops.
    func fontFiles(inPack name: String) throws -> [String] {
        guard let pack = try pack(named: name) else { return [] }

        let directory = pack.directory.appendingPathComponent("fonts", isDirectory: true)

        return try entries(in: directory).map { directory.appendingPathComponent($0).path }
    }

    // A file that is not there is nil, and one that is there but cannot be read stops.
    package func contents(of file: URL) throws -> Data? {
        guard isFile(file) else { return nil }
        guard let data = FileManager.default.contents(atPath: file.path) else {
            throw PackError.unreadableFile(file: file.path)
        }

        return data
    }

    // Whether a file that is not a directory is there.
    func isFile(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    // MARK: - Private
    // The directory of the pack `name` names, installed or shipped, or nil where there is none. A name both an
    // installed pack and a shipped one take stops.
    private func directory(ofPackNamed name: String) throws -> URL? {
        let installedDirectory = installed.appendingPathComponent(name, isDirectory: true)
        let shippedDirectory = shipped.appendingPathComponent(name, isDirectory: true)
        let isInstalled = isDirectory(installedDirectory)
        let isShipped = isDirectory(shippedDirectory)
        guard !(isInstalled && isShipped) else {
            throw PackError.duplicatePack(
                place: Place(file: installedDirectory.appendingPathComponent("pack.json").path, components: []),
                name: name,
                shipped: shippedDirectory.path
            )
        }

        guard isInstalled else { return isShipped ? shippedDirectory : nil }

        return installedDirectory
    }

    // Removes a directory an install leaves under a hidden name. A directory copied from a pack keeps its mode, and
    // one nothing can be removed from is made writable first. What still cannot be removed stays under its hidden name,
    // which no listing reads.
    private func remove(_ directory: URL) {
        let files = FileManager.default
        let entries = files.enumerator(at: directory, includingPropertiesForKeys: [.isDirectoryKey])?.allObjects as? [URL] ?? []
        ([directory] + entries).filter(isDirectory).forEach { directory in
            guard let mode = (try? files.attributesOfItem(atPath: directory.path))?[.posixPermissions] as? Int else { return }

            try? files.setAttributes([.posixPermissions: mode | 0o200], ofItemAtPath: directory.path)
        }
        try? files.removeItem(at: directory)
    }

    private func manifest(in directory: URL) throws -> PackManifest {
        let file = directory.appendingPathComponent("pack.json")
        guard let data = try contents(of: file) else {
            throw PackError.missingManifest(place: Place(file: file.path, components: []))
        }

        return try reader.manifest(from: data, file: file.path)
    }

    // What a directory holds, in name order, so a listing does not depend on the order the disk gives. A hidden entry,
    // such as `.gitkeep` or `.DS_Store`, is not part of what it holds. A directory that is not there holds nothing, and
    // one that is there but cannot be read stops.
    private func entries(in directory: URL) throws -> [String] {
        guard isDirectory(directory) else { return [] }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            throw PackError.unreadableFile(file: directory.path)
        }

        return names.filter { !$0.hasPrefix(".") }.sorted()
    }
}
