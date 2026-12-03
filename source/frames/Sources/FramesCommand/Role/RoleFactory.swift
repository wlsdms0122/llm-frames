//
//  RoleFactory.swift
//  FramesCommand
//
//  Created by JSilver on 11/17/26.
//

import Foundation
import Frames
import FramesAVFoundation
import FramesCoreText
import FramesQuartz

// Builds the roles and the shaping provider by the names the global options give. The decoder is built once and handed to
// everything that reads media, so a file is opened the same way by all of them.
struct RoleFactory: Sendable {
    // MARK: - Property
    // The share of the machine's memory a run's budget is where `--memory` is not written (FRAMES-30 The option).
    private static let defaultMemoryFraction = 0.375

    private let decoders = RoleTable<@Sendable (MemoryBudget) -> any MediaDecoder & MediaFactProvider>(
        role: "decoder",
        option: "--decoder",
        defaultName: "avfoundation",
        builders: [
            "avfoundation": { AVFoundationDecoder(conversion: .gpu, budget: $0) },
            "avfoundation-cpu": { AVFoundationDecoder(conversion: .cpu, budget: $0) }
        ]
    )
    private let renderers = RoleTable<@Sendable (any MediaDecoder, MemoryBudget) -> any Renderer>(
        role: "renderer",
        option: "--renderer",
        defaultName: "metal",
        builders: [
            "metal": { MetalRenderer(decoder: $0, budget: $1) },
            "quartz": { QuartzRenderer(decoder: $0, budget: $1) }
        ]
    )
    private let mixers = RoleTable<@Sendable (any MediaDecoder) -> any Mixer>(
        role: "mixer",
        option: "--mixer",
        defaultName: "avfoundation",
        builders: ["avfoundation": { AVFoundationMixer(decoder: $0) }]
    )
    private let encoders = RoleTable<@Sendable () -> any Frames.Encoder>(
        role: "encoder",
        option: "--encoder",
        defaultName: "avfoundation",
        builders: ["avfoundation": { AVFoundationEncoder() }]
    )
    private let shapers = RoleTable<@Sendable () -> any ShapingProvider>(
        role: "shaping provider",
        option: "--shaper",
        defaultName: "coretext",
        builders: ["coretext": { CoreTextShaper() }]
    )

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // The global options that pick each role and the shaping provider, in the order usage writes them.
    var rules: [OptionRule] {
        [decoders.rule, renderers.rule, mixers.rule, encoders.rule, shapers.rule]
    }

    // The names of the implementations that fill the four roles.
    func names(for options: GlobalOptions) -> RoleNames {
        RoleNames(
            decoder: decoders.name(options.decoder),
            renderer: renderers.name(options.renderer),
            mixer: mixers.name(options.mixer),
            encoder: encoders.name(options.encoder)
        )
    }

    // The roles of one invocation, which share its memory budget: `--memory`, or the default share of the machine's.
    func roles(for options: GlobalOptions) throws -> Roles {
        let limit = options.memory ?? MemorySize(
            fraction: Self.defaultMemoryFraction,
            of: ProcessInfo.processInfo.physicalMemory
        )
        let budget = MemoryBudget(limit: limit)
        let decoder = try decoders.builder(named: options.decoder)(budget)

        return Roles(
            budget: budget,
            decoder: decoder,
            renderer: try renderers.builder(named: options.renderer)(decoder, budget),
            mixer: try mixers.builder(named: options.mixer)(decoder),
            encoder: try encoders.builder(named: options.encoder)(),
            shaper: try shapers.builder(named: options.shaper)()
        )
    }

    // MARK: - Private
}
