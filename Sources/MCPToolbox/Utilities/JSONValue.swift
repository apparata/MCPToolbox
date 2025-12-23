import Foundation

public enum JSONValue: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
}

extension JSONValue: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let boolValue = try? container.decode(Bool.self) {
            self = .bool(boolValue)
        } else if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let doubleValue = try? container.decode(Double.self) {
            self = .double(doubleValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let arrayValue = try? container.decode([JSONValue].self) {
            self = .array(arrayValue)
        } else if let objectValue = try? container.decode([String: JSONValue].self) {
            self = .object(objectValue)
        } else {
            throw DecodingError.typeMismatch(
                JSONValue.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Unable to decode JSON value"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()

        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }
}

extension JSONValue: ExpressibleByNilLiteral {
    public init(nilLiteral: ()) {
        self = .null
    }
}

extension JSONValue: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {
        self = .bool(value)
    }
}

extension JSONValue: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self = .int(value)
    }
}

extension JSONValue: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) {
        self = .double(value)
    }
}

extension JSONValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

extension JSONValue: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: JSONValue...) {
        self = .array(elements)
    }
}

extension JSONValue: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}

extension JSONValue {
    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        if case .int(let value) = self { return value }
        return nil
    }

    public var doubleValue: Double? {
        switch self {
        case .double(let value): return value
        case .int(let value): return Double(value)
        default: return nil
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let dict) = self {
            return dict[key]
        }
        return nil
    }

    public subscript(index: Int) -> JSONValue? {
        if case .array(let arr) = self, index >= 0 && index < arr.count {
            return arr[index]
        }
        return nil
    }
}

public final class JSONSchema: Codable, Sendable, Hashable {
    public let type: String?
    public let description: String?
    public let properties: [String: JSONSchema]?
    public let required: [String]?
    public let items: JSONSchema?
    public let additionalProperties: JSONSchemaAdditionalProperties?
    public let `enum`: [JSONValue]?

    public init(
        type: String? = nil,
        description: String? = nil,
        properties: [String: JSONSchema]? = nil,
        required: [String]? = nil,
        items: JSONSchema? = nil,
        additionalProperties: JSONSchemaAdditionalProperties? = nil,
        `enum`: [JSONValue]? = nil
    ) {
        self.type = type
        self.description = description
        self.properties = properties
        self.required = required
        self.items = items
        self.additionalProperties = additionalProperties
        self.enum = `enum`
    }

    public static func == (lhs: JSONSchema, rhs: JSONSchema) -> Bool {
        lhs.type == rhs.type &&
        lhs.description == rhs.description &&
        lhs.properties == rhs.properties &&
        lhs.required == rhs.required &&
        lhs.items == rhs.items &&
        lhs.additionalProperties == rhs.additionalProperties &&
        lhs.enum == rhs.enum
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(type)
        hasher.combine(description)
        hasher.combine(properties)
        hasher.combine(required)
        hasher.combine(items)
        hasher.combine(additionalProperties)
        hasher.combine(`enum`)
    }

    public static let string = JSONSchema(type: "string")
    public static let number = JSONSchema(type: "number")
    public static let integer = JSONSchema(type: "integer")
    public static let boolean = JSONSchema(type: "boolean")
    public static let null = JSONSchema(type: "null")

    public static func string(description: String) -> JSONSchema {
        JSONSchema(type: "string", description: description)
    }

    public static func number(description: String) -> JSONSchema {
        JSONSchema(type: "number", description: description)
    }

    public static func integer(description: String) -> JSONSchema {
        JSONSchema(type: "integer", description: description)
    }

    public static func boolean(description: String) -> JSONSchema {
        JSONSchema(type: "boolean", description: description)
    }

    public static func array(items: JSONSchema, description: String? = nil) -> JSONSchema {
        JSONSchema(type: "array", description: description, items: items)
    }

    public static func object(
        properties: [String: JSONSchema],
        required: [String]? = nil,
        description: String? = nil
    ) -> JSONSchema {
        JSONSchema(type: "object", description: description, properties: properties, required: required)
    }
}

public indirect enum JSONSchemaAdditionalProperties: Codable, Sendable, Hashable {
    case bool(Bool)
    case schema(JSONSchema)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let boolValue = try? container.decode(Bool.self) {
            self = .bool(boolValue)
        } else if let schemaValue = try? container.decode(JSONSchema.self) {
            self = .schema(schemaValue)
        } else {
            throw DecodingError.typeMismatch(
                JSONSchemaAdditionalProperties.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected Bool or JSONSchema"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .bool(let value):
            try container.encode(value)
        case .schema(let value):
            try container.encode(value)
        }
    }
}
