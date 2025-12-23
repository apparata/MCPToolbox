import Foundation

public enum JSONRPCVersion: String, Sendable, Codable {
    case v2_0 = "2.0"
}

public enum RequestID: Sendable, Hashable {
    case string(String)
    case int(Int)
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

public struct JSONRPCRequest<Params: Codable & Sendable>: Codable, Sendable {
    public let jsonrpc: JSONRPCVersion
    public let id: RequestID
    public let method: String
    public let params: Params?

    public init(id: RequestID, method: String, params: Params? = nil) {
        self.jsonrpc = .v2_0
        self.id = id
        self.method = method
        self.params = params
    }
}

public struct JSONRPCNotification<Params: Codable & Sendable>: Codable, Sendable {
    public let jsonrpc: JSONRPCVersion
    public let method: String
    public let params: Params?

    public init(method: String, params: Params? = nil) {
        self.jsonrpc = .v2_0
        self.method = method
        self.params = params
    }
}

public struct JSONRPCResponse<Result: Codable & Sendable>: Codable, Sendable {
    public let jsonrpc: JSONRPCVersion
    public let id: RequestID
    public let result: Result?
    public let error: JSONRPCErrorObject?

    public init(id: RequestID, result: Result) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = result
        self.error = nil
    }

    public init(id: RequestID, error: JSONRPCErrorObject) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = nil
        self.error = error
    }
}

public struct JSONRPCErrorObject: Codable, Sendable {
    public let code: Int
    public let message: String
    public let data: JSONValue?

    public init(code: Int, message: String, data: JSONValue? = nil) {
        self.code = code
        self.message = message
        self.data = data
    }

    public init(code: JSONRPCErrorCode, message: String? = nil, data: JSONValue? = nil) {
        self.code = code.rawValue
        self.message = message ?? code.defaultMessage
        self.data = data
    }
}

public struct AnyJSONRPCRequest: Codable, Sendable {
    public let jsonrpc: JSONRPCVersion
    public let id: RequestID?
    public let method: String
    public let params: JSONValue?

    public init(id: RequestID?, method: String, params: JSONValue? = nil) {
        self.jsonrpc = .v2_0
        self.id = id
        self.method = method
        self.params = params
    }

    public var isNotification: Bool {
        id == nil
    }

    public var isRequest: Bool {
        id != nil
    }
}

public struct AnyJSONRPCResponse: Codable, Sendable {
    public let jsonrpc: JSONRPCVersion
    public let id: RequestID
    public let result: JSONValue?
    public let error: JSONRPCErrorObject?

    public init(id: RequestID, result: JSONValue) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = result
        self.error = nil
    }

    public init(id: RequestID, error: JSONRPCErrorObject) {
        self.jsonrpc = .v2_0
        self.id = id
        self.result = nil
        self.error = error
    }
}
