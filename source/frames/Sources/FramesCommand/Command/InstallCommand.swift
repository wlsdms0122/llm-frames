//
//  InstallCommand.swift
//  FramesCommand
//
//  Created by JSilver on 11/30/26.
//

import Foundation
import Frames

// Installs the pack a directory holds: checks it as a pack is checked when it is used, its tools as they are when
// they are listed, and copies it to where installed packs live, in the place of an installed pack of its name. It
// runs nothing from the pack, and prints the directory the pack is installed in.
struct InstallCommand: Command {
    // MARK: - Property
    let name = "install"
    let synopsis = "<directory>"
    let summary = "Installs the pack a directory holds, in the place of an installed pack of its name, once it "
        + "passes the checks of a pack that is used. It runs nothing from the pack."

    // MARK: - Initializer
    init() { }

    // MARK: - Lifecycle
    func run(
        _ options: InstallOptions,
        in context: CommandContext
    ) throws {
        // The pack takes the name it is given by, and a link to a directory installs the directory it leads to.
        let directory = URL(fileURLWithPath: options.directory, isDirectory: true).standardizedFileURL
        let packs = context.packs
        let pack = try packs.pack(named: directory.lastPathComponent, in: directory.resolvingSymlinksInPath())
        _ = try context.tools.tools(in: pack)

        context.output.write(try packs.install(pack).directory.path + "\n")
    }

    // MARK: - Public
    // MARK: - Private
}
