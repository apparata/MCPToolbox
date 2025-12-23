import Foundation

public enum JSONRPCErrorCode: Int, Sendable {
    case parseError = -32700
    case invalidRequest = -32600
    case methodNotFound = -32601
    case invalidParams = -32602
    case internalError = -32603

    case serverErrorStart = -32099
    case serverErrorEnd = -32000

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

public struct JSONRPCError: Error, Sendable {
    public let code: Int
    public let message: String
    public let data: JSONValue?

    public init(code: JSONRPCErrorCode, message: String? = nil, data: JSONValue? = nil) {
        self.code = code.rawValue
        self.message = message ?? code.defaultMessage
        self.data = data
    }

    public init(code: Int, message: String, data: JSONValue? = nil) {
        self.code = code
        self.message = message
        self.data = data
    }

    public var errorObject: JSONRPCErrorObject {
        JSONRPCErrorObject(code: code, message: message, data: data)
    }

    public static let parseError = JSONRPCError(code: .parseError)
    public static let invalidRequest = JSONRPCError(code: .invalidRequest)
    public static let methodNotFound = JSONRPCError(code: .methodNotFound)
    public static let invalidParams = JSONRPCError(code: .invalidParams)
    public static let internalError = JSONRPCError(code: .internalError)
}
