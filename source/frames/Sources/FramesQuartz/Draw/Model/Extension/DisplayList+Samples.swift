//
//  DisplayList+Samples.swift
//  FramesQuartz
//
//  Created by JSilver on 11/30/26.
//

import Frames

extension DisplayList {
    // MARK: - Property
    // Whether the list is given as sample lists, itself or in a nested list one of its pictures shows. A track
    // matte's source is not among them: it is drawn apart into the coverage its item is multiplied by.
    var holdsSamples: Bool {
        guard case let .items(items) = content else { return true }

        return items.contains { item in
            guard case let .picture(picture) = item.content, case let .displayList(list) = picture.source else {
                return false
            }

            return list.holdsSamples
        }
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
