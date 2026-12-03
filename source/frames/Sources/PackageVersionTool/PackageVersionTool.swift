//
//  PackageVersionTool.swift
//  PackageVersionTool
//
//  Created by JSilver on 12/2/26.
//

import Foundation

// Writes `FramesVersion` from the `version` key of the `[package]` table of a manifest. The key is read as the manifest
// writes it, a basic string on a line of its own, and taken only as `major.minor.patch`, so frames reports the very
// string its manifest holds.
@main
struct PackageVersionTool {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.count == 2 else {
            fail("usage: PackageVersionTool <manifest.toml> <FramesVersion.swift>")
        }

        let manifest = URL(filePath: arguments[0])
        let output = URL(filePath: arguments[1])
        do {
            let version = try version(of: String(contentsOf: manifest, encoding: .utf8))

            try """
            // The version of frames this build describes, which machine output and the resolved document are stamped
            // with.
            package enum FramesVersion {
                package static let current = "\(version)"
            }

            """.write(to: output, atomically: true, encoding: .utf8)
        } catch {
            fail("\(manifest.path): \(error)")
        }
    }

    // MARK: - Private
    private static func version(of manifest: String) throws -> String {
        var table = ""
        for line in manifest.split(separator: "\n", omittingEmptySubsequences: false) {
            let content = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
                .trimmingCharacters(in: .whitespaces)
            if content.hasPrefix("[") {
                table = content
                continue
            }
            guard table == "[package]", let equals = content.firstIndex(of: "=") else { continue }
            guard content[..<equals].trimmingCharacters(in: .whitespaces) == "version" else { continue }

            let value = content[content.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            guard let version = Self.version(quoted: value) else {
                throw PackageVersionToolError.unreadableVersion(value)
            }

            return version
        }

        throw PackageVersionToolError.undeclaredVersion
    }

    private static func version(quoted value: String) -> String? {
        guard value.count > 2, value.hasPrefix("\""), value.hasSuffix("\"") else { return nil }

        let version = String(value.dropFirst().dropLast())
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        let isNumber = { (part: Substring) in
            !part.isEmpty && part.allSatisfy { ("0"..."9").contains($0) } && (part == "0" || part.first != "0")
        }
        guard parts.count == 3, parts.allSatisfy(isNumber) else { return nil }

        return version
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("error: \(message)\n".utf8))
        exit(1)
    }
}
