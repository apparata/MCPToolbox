import Foundation

public protocol MCPResourceHandler: Sendable {
    var uri: String { get }
    var name: String { get }
    var description: String? { get }
    var mimeType: String? { get }

    func read() async throws -> [ResourceContents]
}

public struct AnyMCPResourceHandler: Sendable {
    private let _uri: @Sendable () -> String
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String?
    private let _mimeType: @Sendable () -> String?
    private let _read: @Sendable () async throws -> [ResourceContents]

    public init<T: MCPResourceHandler>(_ handler: T) {
        self._uri = { handler.uri }
        self._name = { handler.name }
        self._description = { handler.description }
        self._mimeType = { handler.mimeType }
        self._read = { try await handler.read() }
    }

    public var uri: String { _uri() }
    public var name: String { _name() }
    public var description: String? { _description() }
    public var mimeType: String? { _mimeType() }

    public func read() async throws -> [ResourceContents] {
        try await _read()
    }

    public var resource: Resource {
        Resource(uri: uri, name: name, description: description, mimeType: mimeType)
    }
}

public actor ResourceRegistry {
    private var resources: [String: AnyMCPResourceHandler] = [:]

    public init() {}

    public func register(_ handler: some MCPResourceHandler) {
        resources[handler.uri] = AnyMCPResourceHandler(handler)
    }

    public func unregister(uri: String) {
        resources.removeValue(forKey: uri)
    }

    public func get(uri: String) -> AnyMCPResourceHandler? {
        resources[uri]
    }

    public func list() -> [Resource] {
        resources.values.map { $0.resource }
    }

    public func read(uri: String) async throws -> [ResourceContents] {
        guard let handler = resources[uri] else {
            throw ResourceError.notFound(uri: uri)
        }
        return try await handler.read()
    }
}

public enum ResourceError: Error, LocalizedError {
    case notFound(uri: String)
    case readFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notFound(let uri):
            return "Resource not found: \(uri)"
        case .readFailed(let message):
            return "Failed to read resource: \(message)"
        }
    }
}

public struct ClosureResourceHandler: MCPResourceHandler {
    public let uri: String
    public let name: String
    public let description: String?
    public let mimeType: String?
    private let handler: @Sendable () async throws -> [ResourceContents]

    public init(
        uri: String,
        name: String,
        description: String? = nil,
        mimeType: String? = nil,
        handler: @escaping @Sendable () async throws -> [ResourceContents]
    ) {
        self.uri = uri
        self.name = name
        self.description = description
        self.mimeType = mimeType
        self.handler = handler
    }

    public func read() async throws -> [ResourceContents] {
        try await handler()
    }
}

public struct StaticTextResource: MCPResourceHandler {
    public let uri: String
    public let name: String
    public let description: String?
    public let mimeType: String?
    private let text: String

    public init(
        uri: String,
        name: String,
        description: String? = nil,
        mimeType: String? = "text/plain",
        text: String
    ) {
        self.uri = uri
        self.name = name
        self.description = description
        self.mimeType = mimeType
        self.text = text
    }

    public func read() async throws -> [ResourceContents] {
        [.text(TextResourceContents(uri: uri, mimeType: mimeType, text: text))]
    }
}
