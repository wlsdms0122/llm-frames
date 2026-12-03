//
//  PackageVersion.swift
//  PackageVersion
//
//  Created by JSilver on 12/2/26.
//

import Foundation
import PackagePlugin

// Writes `FramesVersion` from the `[package] version` of the manifest at the root of the repository, the package's one
// version, before each build of the target, and `FramesCommit` from the commit the repository's checkout is at, before
// every build, since no input file of the package changes with a commit.
@main
struct PackageVersion: BuildToolPlugin {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Lifecycle
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let repository = context.package.directoryURL.appending(path: "../..").standardized
        let manifest = repository.appending(path: "manifest.toml")
        let output = context.pluginWorkDirectoryURL.appending(path: "FramesVersion.swift")
        let commitDirectory = context.pluginWorkDirectoryURL.appending(path: "commit")

        return [
            .buildCommand(
                displayName: "Reading the version of frames from \(manifest.path)",
                executable: try context.tool(named: "PackageVersionTool").url,
                arguments: [manifest.path, output.path],
                inputFiles: [manifest],
                outputFiles: [output]
            ),
            .prebuildCommand(
                displayName: "Reading the commit of \(repository.path)",
                executable: URL(filePath: "/bin/sh"),
                arguments: [
                    "-c",
                    Self.commitScript,
                    "commit",
                    repository.path,
                    commitDirectory.appending(path: "FramesCommit.swift").path,
                    context.pluginWorkDirectoryURL.appending(path: "FramesCommit.swift.new").path
                ],
                outputFilesDirectory: commitDirectory
            )
        ]
    }

    // MARK: - Public
    // MARK: - Private
    // Writes the file only where its text changes, so a build at the same commit compiles nothing again. A checkout
    // git cannot read, or a copy without one, gives no commit.
    private static let commitScript = """
        mkdir -p "$(dirname "$2")"
        commit=$(/usr/bin/git -C "$1" rev-parse --short=8 HEAD 2>/dev/null)
        if [ -n "$commit" ]; then value="\\"$commit\\""; else value="nil"; fi
        printf '%s\\n' \
            '// The commit this build of frames was built from, nil for a build outside a git checkout.' \
            'package enum FramesCommit {' \
            "    package static let current: String? = $value" \
            '}' > "$3"
        cmp -s "$3" "$2" || mv "$3" "$2"
        rm -f "$3"
        """
}
