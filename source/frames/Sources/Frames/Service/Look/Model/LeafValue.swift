//
//  LeafValue.swift
//  Frames
//
//  Created by JSilver on 11/19/26.
//

// A timed leaf's value once resolved: a number, a colour, numbers moved as one (a point, an offset, a padding), or a
// clip area or the point a placement name gives of one, whose numbers only evaluation knows. Numbers interpolate
// linearly and per component, and a colour per channel, straight, on the encoded form.
enum LeafValue: Interpolable {
    case number(Double)
    case color(Color)
    case numbers([Double])
    case area(ClipArea)
    case point(ClipArea, name: String)

    // MARK: - Property
    var isNumber: Bool {
        guard case .number = self else { return false }

        return true
    }

    // MARK: - Initializer
    // MARK: - Public
    static func interpolate(
        from start: LeafValue,
        to end: LeafValue,
        progress: Double
    ) -> LeafValue {
        switch (start, end) {
        case let (.number(start), .number(end)):
            .number(.interpolate(from: start, to: end, progress: progress))

        case let (.numbers(start), .numbers(end)):
            .numbers(.interpolate(from: start, to: end, progress: progress))

        case let (.color(start), .color(end)):
            .color(.interpolate(from: start, to: end, progress: progress))

        default:
            progress < 1 ? start : end
        }
    }

    // The value a sampled leaf takes where it is used, clamped to its domain. A colour is held to its range as it is
    // interpolated, since that range depends on the span's keyframes.
    func clamped(to domain: NumberDomain) -> LeafValue {
        switch self {
        case let .number(number):
            .number(domain.clamped(number))

        case let .numbers(numbers):
            .numbers(numbers.map(domain.clamped))

        case .color, .area, .point:
            self
        }
    }

    // MARK: - Private
}
