import Foundation

/// A type that can represent any JSON value.
///
/// `JSONValue` is a type-safe representation of JSON data that can be used
/// for dynamic JSON handling. It supports all JSON value types: null, boolean,
/// number (integer or floating-point), string, array, and object.
///
/// ## Example
///
/// ```swift
/// let json: JSONValue = [
///     "name": "John",
///     "age": 30,
///     "active": true,
///     "scores": [95, 87, 92]
/// ]
///
/// if let name = json["name"]?.stringValue {
///     print("Name: \(name)")
/// }
/// ```
public enum JSONValue: Sendable, Hashable {
    /// A JSON null value.
    case null

    /// A JSON boolean value.
    case bool(Bool)

    /// A JSON integer value.
    case int(Int)

    /// A JSON floating-point value.
    case double(Double)

    /// A JSON string value.
    case string(String)

    /// A JSON array value.
    case array([JSONValue])

    /// A JSON object value.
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
    /// Creates a null JSON value.
    public init(nilLiteral: ()) {
        self = .null
    }
}

extension JSONValue: ExpressibleByBooleanLiteral {
    /// Creates a boolean JSON value.
    public init(booleanLiteral value: Bool) {
        self = .bool(value)
    }
}

extension JSONValue: ExpressibleByIntegerLiteral {
    /// Creates an integer JSON value.
    public init(integerLiteral value: Int) {
        self = .int(value)
    }
}

extension JSONValue: ExpressibleByFloatLiteral {
    /// Creates a floating-point JSON value.
    public init(floatLiteral value: Double) {
        self = .double(value)
    }
}

extension JSONValue: ExpressibleByStringLiteral {
    /// Creates a string JSON value.
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

extension JSONValue: ExpressibleByArrayLiteral {
    /// Creates an array JSON value.
    public init(arrayLiteral elements: JSONValue...) {
        self = .array(elements)
    }
}

extension JSONValue: ExpressibleByDictionaryLiteral {
    /// Creates an object JSON value.
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}

extension JSONValue {
    /// Extracts the boolean value, if this is a boolean.
    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    /// Extracts the integer value, if this is an integer.
    public var intValue: Int? {
        if case .int(let value) = self { return value }
        return nil
    }

    /// Extracts the floating-point value, if this is a number.
    ///
    /// Also converts integers to double.
    public var doubleValue: Double? {
        switch self {
        case .double(let value): return value
        case .int(let value): return Double(value)
        default: return nil
        }
    }

    /// Extracts the string value, if this is a string.
    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    /// Extracts the array value, if this is an array.
    public var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    /// Extracts the object value, if this is an object.
    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    /// Whether this is a null value.
    public var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    /// Accesses a value in an object by key.
    ///
    /// - Parameter key: The key to look up.
    /// - Returns: The value, or `nil` if not an object or key not found.
    public subscript(key: String) -> JSONValue? {
        if case .object(let dict) = self {
            return dict[key]
        }
        return nil
    }

    /// Accesses a value in an array by index.
    ///
    /// - Parameter index: The array index.
    /// - Returns: The value, or `nil` if not an array or index out of bounds.
    public subscript(index: Int) -> JSONValue? {
        if case .array(let arr) = self, index >= 0 && index < arr.count {
            return arr[index]
        }
        return nil
    }
}

// MARK: - JSON Schema

/// A JSON Schema definition for describing data structures.
///
/// JSON Schema is used to describe the expected format of tool inputs
/// and elicitation responses.
///
/// ## Example
///
/// ```swift
/// let schema = JSONSchema.object(
///     properties: [
///         "name": .string(description: "User's name"),
///         "age": .integer(description: "User's age")
///     ],
///     required: ["name"]
/// )
/// ```
public final class JSONSchema: Codable, Sendable, Hashable {
    /// The type of this schema (e.g., "string", "number", "object").
    public let type: String?

    /// A description of what this schema represents.
    public let description: String?

    /// Properties for object schemas.
    public let properties: [String: JSONSchema]?

    /// Required property names for object schemas.
    public let required: [String]?

    /// Item schema for array schemas.
    public let items: JSONSchema?

    /// Whether additional properties are allowed for objects.
    public let additionalProperties: JSONSchemaAdditionalProperties?

    /// Enumerated valid values.
    public let `enum`: [JSONValue]?

    /// Creates a JSON schema.
    ///
    /// - Parameters:
    ///   - type: The schema type.
    ///   - description: Optional description.
    ///   - properties: Properties for objects.
    ///   - required: Required property names.
    ///   - items: Item schema for arrays.
    ///   - additionalProperties: Additional properties setting.
    ///   - enum: Enumerated valid values.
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

    /// A string schema.
    public static let string = JSONSchema(type: "string")

    /// A number schema.
    public static let number = JSONSchema(type: "number")

    /// An integer schema.
    public static let integer = JSONSchema(type: "integer")

    /// A boolean schema.
    public static let boolean = JSONSchema(type: "boolean")

    /// A null schema.
    public static let null = JSONSchema(type: "null")

    /// Creates a string schema with a description.
    ///
    /// - Parameter description: The description.
    /// - Returns: A string schema.
    public static func string(description: String) -> JSONSchema {
        JSONSchema(type: "string", description: description)
    }

    /// Creates a number schema with a description.
    ///
    /// - Parameter description: The description.
    /// - Returns: A number schema.
    public static func number(description: String) -> JSONSchema {
        JSONSchema(type: "number", description: description)
    }

    /// Creates an integer schema with a description.
    ///
    /// - Parameter description: The description.
    /// - Returns: An integer schema.
    public static func integer(description: String) -> JSONSchema {
        JSONSchema(type: "integer", description: description)
    }

    /// Creates a boolean schema with a description.
    ///
    /// - Parameter description: The description.
    /// - Returns: A boolean schema.
    public static func boolean(description: String) -> JSONSchema {
        JSONSchema(type: "boolean", description: description)
    }

    /// Creates an array schema.
    ///
    /// - Parameters:
    ///   - items: The schema for array items.
    ///   - description: Optional description.
    /// - Returns: An array schema.
    public static func array(items: JSONSchema, description: String? = nil) -> JSONSchema {
        JSONSchema(type: "array", description: description, items: items)
    }

    /// Creates an object schema.
    ///
    /// - Parameters:
    ///   - properties: The property schemas.
    ///   - required: The required property names.
    ///   - description: Optional description.
    /// - Returns: An object schema.
    public static func object(
        properties: [String: JSONSchema],
        required: [String]? = nil,
        description: String? = nil
    ) -> JSONSchema {
        JSONSchema(type: "object", description: description, properties: properties, required: required)
    }
}

/// Additional properties setting for JSON Schema objects.
///
/// Can be either a boolean (allow/disallow all additional properties)
/// or a schema that additional properties must conform to.
public indirect enum JSONSchemaAdditionalProperties: Codable, Sendable, Hashable {
    /// Allow or disallow all additional properties.
    case bool(Bool)

    /// Additional properties must conform to this schema.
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
