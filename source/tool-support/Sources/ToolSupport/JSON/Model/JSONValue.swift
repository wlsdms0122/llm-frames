//
//  JSONValue.swift
//  ToolSupport
//
//  Created by JSilver on 11/15/26.
//

public enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)

    // MARK: - Property
    public var objectValue: JSONObject? {
        guard case let .object(object) = self else { return nil }
        return object
    }

    public var arrayValue: [JSONValue]? {
        guard case let .array(elements) = self else { return nil }
        return elements
    }

    public var stringValue: String? {
        guard case let .string(string) = self else { return nil }
        return string
    }

    public var numberValue: Double? {
        guard case let .number(number) = self else { return nil }
        return number
    }

    var boolValue: Bool? {
        guard case let .bool(bool) = self else { return nil }
        return bool
    }

    // MARK: - Initializer
    // MARK: - Public
    // A time or a position to the nearest millionth, as frames' machine output writes them, so the floating point
    // noise of a computed value stays out of the output.
    public static func measure(_ value: Double) -> JSONValue {
        .number((value * 1_000_000).rounded() / 1_000_000)
    }

    // MARK: - Private
}
