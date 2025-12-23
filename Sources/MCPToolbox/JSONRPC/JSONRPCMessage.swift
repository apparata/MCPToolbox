import Foundation

/// The JSON-RPC protocol version.
public enum JSONRPCVersion: String, Sendable, Codable {
    /// JSON-RPC 2.0.
    case v2_0 = "2.0"
}

/// A JSON-RPC request identifier.
///
/// Request IDs can be strings, integers, or null. They are used to
/// correlate responses with requests.
public enum RequestID: Sendable, Hashable {
    /// A string request ID.
    case string(String)

    /// An integer request ID.
    case int(Int)

    /// A null request ID (for notifications).
    case null
}

extension RequestID: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else {
            throw DecodingError.typeMismatch(
                RequestID.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected String, Int, or null for request ID"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }
}

/// A JSON-RPC request with typed parameters.
///
/// Requests have an ID and expect a response from the receiver.
public struct JSONRPCRequest<Params: Codable & Sendable>: Codable, Sendable {
    /// The JSON-RPC version, always "2.0".
    public let jsonrpc: JSONRPCVersion

    /// The request identifier.
    public let id: RequestID

    /// The method to invoke.
    public let method: String

    /// Optional parameters for the method.
    public let params: Params?

    /// Creates a JSON-RPC request.
    ///
    /// - Parameters:
    ///   - id: The request identifier.
    ///   - method: The method name.
    ///   - params: Optional parameters.
    public init(id: RequestID, method: String, params: Params? = nil) {
        self.jsonrpc = .v2_0
        self.id = id
        self.method = method
        self.params = params
    }
}

/// A JSON-RPC notification with typed parameters.
///
/// Notifications do not have an ID and do not expect a response.
public struct JSONRPCNotification<Params: Codable & Sendable>: Codable, Sendable {
    /// The JSON-RPC version, always "2.0".
    public let jsonrpc: JSONRPCVersion

    /// The notification method.
    public let method: String

    /// Optional parameters for the notification.
    public let params: Params?

    /// Creates a JSON-RPC notification.
    ///
    /// - Parameters:
    ///   - method: The method name.
    ///   - params: Optional parameters.
    public init(method: String, params: Params? = nil) {
        self.jsonrpc = .v2_0
        self.method = method
        self.params = params
    }
}

/// A JSON-RPC response with a typed result.
///
/// Responses contain either a result or an error, but not both.
public struct JSONRPCResponse<Result: Codable & Sendable>: Codable, Sendable {
    /// The JSON-RPC version, always "2.0".
    public let jsonrpc: JSONRPCVersion

    /// The request ID this response corresponds to.
    public let id: RequestID

    /// The result, if successful.
    public let result: Result?

    /// The error, if the request failed.
    public let error: JSONRPCErrorObject?

    /// Creates a successful JSON-RPC response.
    ///
    /// - Parameters:
    ///   - id: The request ID.
    ///   - result: The result value.
    public init(id: RequestID, result: Result) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = result
        self.error = nil
    }

    /// Creates an error JSON-RPC response.
    ///
    /// - Parameters:
    ///   - id: The request ID.
    ///   - error: The error object.
    public init(id: RequestID, error: JSONRPCErrorObject) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = nil
        self.error = error
    }
}

/// A JSON-RPC error object.
///
/// Error objects contain a numeric code, a message, and optional data.
public struct JSONRPCErrorObject: Codable, Sendable {
    /// The error code.
    public let code: Int

    /// A short description of the error.
    public let message: String

    /// Optional additional data about the error.
    public let data: JSONValue?

    /// Creates an error object.
    ///
    /// - Parameters:
    ///   - code: The error code.
    ///   - message: The error message.
    ///   - data: Optional additional data.
    public init(code: Int, message: String, data: JSONValue? = nil) {
        self.code = code
        self.message = message
        self.data = data
    }

    /// Creates an error object from a standard error code.
    ///
    /// - Parameters:
    ///   - code: The standard error code.
    ///   - message: Optional custom message. Uses the default if not provided.
    ///   - data: Optional additional data.
    public init(code: JSONRPCErrorCode, message: String? = nil, data: JSONValue? = nil) {
        self.code = code.rawValue
        self.message = message ?? code.defaultMessage
        self.data = data
    }
}

/// A type-erased JSON-RPC request.
///
/// Use this when parsing requests before knowing the parameter types.
public struct AnyJSONRPCRequest: Codable, Sendable {
    /// The JSON-RPC version.
    public let jsonrpc: JSONRPCVersion

    /// The request ID, or `nil` for notifications.
    public let id: RequestID?

    /// The method name.
    public let method: String

    /// The parameters as a JSON value.
    public let params: JSONValue?

    /// Creates a type-erased request.
    ///
    /// - Parameters:
    ///   - id: The request ID, or `nil` for notifications.
    ///   - method: The method name.
    ///   - params: Optional parameters.
    public init(id: RequestID?, method: String, params: JSONValue? = nil) {
        self.jsonrpc = .v2_0
        self.id = id
        self.method = method
        self.params = params
    }

    /// Whether this is a notification (no ID).
    public var isNotification: Bool {
        id == nil
    }

    /// Whether this is a request (has an ID).
    public var isRequest: Bool {
        id != nil
    }
}

/// A type-erased JSON-RPC response.
///
/// Use this when parsing responses before knowing the result types.
public struct AnyJSONRPCResponse: Codable, Sendable {
    /// The JSON-RPC version.
    public let jsonrpc: JSONRPCVersion

    /// The request ID this response corresponds to.
    public let id: RequestID

    /// The result as a JSON value, if successful.
    public let result: JSONValue?

    /// The error, if the request failed.
    public let error: JSONRPCErrorObject?

    /// Creates a successful type-erased response.
    ///
    /// - Parameters:
    ///   - id: The request ID.
    ///   - result: The result value.
    public init(id: RequestID, result: JSONValue) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = result
        self.error = nil
    }

    /// Creates an error type-erased response.
    ///
    /// - Parameters:
    ///   - id: The request ID.
    ///   - error: The error object.
    public init(id: RequestID, error: JSONRPCErrorObject) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = nil
        self.error = error
    }
}
