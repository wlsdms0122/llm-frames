//
//  ShapeGeometryPlan+Case.swift
//  FramesTests
//
//  Created by JSilver on 12/1/26.
//

@testable import Frames

extension ShapeGeometryPlan {
    // MARK: - Property
    // The area of a shape placed by its area, nil for one placed otherwise.
    var area: PropertyValue<AreaValue>? {
        guard case let .area(area, _, _, _) = self else { return nil }

        return area
    }

    // The vertices of a path, nil for a shape placed otherwise.
    var points: [PathVertex<CarriedValue<GeometryPoint>, CarriedValue<Point>>]? {
        guard case let .points(points, _, _, _) = self else { return nil }

        return points
    }

    // MARK: - Initializer
    // MARK: - Public
    // MARK: - Private
}
