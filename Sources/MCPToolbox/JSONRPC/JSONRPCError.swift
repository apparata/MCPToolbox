import Foundation

/// Standard JSON-RPC error codes.
///
/// These codes are defined by the JSON-RPC 2.0 specification.
public enum JSONRPCErrorCode: Int, Sendable {
    /// Invalid JSON was received.
    case parseError = -32700

    /// The JSON is not a valid request object.
    case invalidRequest = -32600

    /// The requested method does not exist.
    case methodNotFound = -32601

    /// The method parameters are invalid.
    case invalidParams = -32602

    /// An internal JSON-RPC error occurred.
    case internalError = -32603

    /// Reserved for implementation-defined server errors (start of range).
    case serverErrorStart = -32099

    /// Reserved for implementation-defined server errors (end of range).
    case serverErrorEnd = -32000

    /// The default error message for this code.
    public var defaultMessage: String {
        switch self {
        case .parseError:
            return "Parse error"
        case .invalidRequest:
            return "Invalid Request"
        case .methodNotFound:
            return "Method not found"
        case .invalidParams:
            return "Invalid params"
        case .internalError:
            return "Internal error"
        case .serverErrorStart, .serverErrorEnd:
            return "Server error"
        }
    }
}

/// A JSON-RPC error that can be thrown.
///
/// This error type can be converted to a ``JSONRPCErrorObject`` for
/// inclusion in a response.
public struct JSONRPCError: Error, Sendable {
    /// The error code.
    public let code: Int

    /// The error message.
    public let message: String

    /// Optional additional error data.
    public let data: JSONValue?

    /// Creates an error from a standard error code.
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

    /// Creates an error with a custom code.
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

    /// Converts this error to an error object for responses.
    public var errorObject: JSONRPCErrorObject {
        JSONRPCErrorObject(code: code, message: message, data: data)
    }

    /// A parse error (invalid JSON).
    public static let parseError = JSONRPCError(code: .parseError)

    /// An invalid request error.
    public static let invalidRequest = JSONRPCError(code: .invalidRequest)

    /// A method not found error.
    public static let methodNotFound = JSONRPCError(code: .methodNotFound)

    /// An invalid params error.
    public static let invalidParams = JSONRPCError(code: .invalidParams)

    /// An internal error.
    public static let internalError = JSONRPCError(code: .internalError)
}
