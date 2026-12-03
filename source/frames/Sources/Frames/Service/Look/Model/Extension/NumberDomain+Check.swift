//
//  NumberDomain+Check.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// A look's written numbers held to their domain.
extension NumberDomain {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // Each number of a leaf's value as written, a list's at its index.
    func check(
        _ value: JSONValue,
        place: Place
    ) throws {
        if let number = value.numberValue {
            guard contains(number) else { throw LookError.outsideDomain(place: place, value: number, domain: self) }

            return
        }

        for (index, element) in (value.arrayValue ?? []).enumerated() {
            guard let number = element.numberValue, !contains(number) else { continue }

            throw LookError.outsideDomain(place: place.appending(index: index), value: number, domain: self)
        }
    }

    // MARK: - Private
}
