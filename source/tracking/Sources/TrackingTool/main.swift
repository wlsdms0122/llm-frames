//
//  main.swift
//  TrackingTool
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import Tracking

exit(TrackTool.run(Array(CommandLine.arguments.dropFirst()), environment: ProcessInfo.processInfo.environment))
