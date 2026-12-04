//
//  ThemeReporter.swift
//  Frames
//
//  Created by JSilver on 12/4/26.
//

// Plans a document and reports the theme its sequence resolves with as `theme` prints it: the document's theme merged
// over the one in effect where it is written, or the theme of the sequence nested at a place (FRAMES-22). It stops
// wherever the plan does.
package struct ThemeReporter: Sendable {
    // MARK: - Property
    private let planner: DocumentPlanner

    // MARK: - Initializer
    package init(planner: DocumentPlanner) {
        self.planner = planner
    }

    // MARK: - Public
    package func theme(
        of document: JSONValue,
        theme: String? = nil,
        arguments: ArgumentFile? = nil,
        nested place: String? = nil
    ) throws -> JSONValue {
        let plan = try planner.plan(document, theme: theme, arguments: arguments)
        guard let place else { return plan.time.theme.value }
        guard let nested = plan.nestedPlan(at: place) else { throw AnalysisError.notNested(place: place) }

        return nested.time.theme.value
    }

    // MARK: - Private
}
