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

// MARK: - Resource Templates

public protocol MCPResourceTemplateHandler: Sendable {
    var uriTemplate: String { get }
    var name: String { get }
    var description: String? { get }
    var mimeType: String? { get }

    func matches(uri: String) -> [String: String]?
    func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents]
}

public struct AnyMCPResourceTemplateHandler: Sendable {
    private let _uriTemplate: @Sendable () -> String
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String?
    private let _mimeType: @Sendable () -> String?
    private let _matches: @Sendable (String) -> [String: String]?
    private let _read: @Sendable (String, [String: String]) async throws -> [ResourceContents]

    public init<T: MCPResourceTemplateHandler>(_ handler: T) {
        self._uriTemplate = { handler.uriTemplate }
        self._name = { handler.name }
        self._description = { handler.description }
        self._mimeType = { handler.mimeType }
        self._matches = { handler.matches(uri: $0) }
        self._read = { try await handler.read(uri: $0, parameters: $1) }
    }

    public var uriTemplate: String { _uriTemplate() }
    public var name: String { _name() }
    public var description: String? { _description() }
    public var mimeType: String? { _mimeType() }

    public func matches(uri: String) -> [String: String]? {
        _matches(uri)
    }

    public func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents] {
        try await _read(uri, parameters)
    }

    public var resourceTemplate: ResourceTemplate {
        ResourceTemplate(uriTemplate: uriTemplate, name: name, description: description, mimeType: mimeType)
    }
}

public actor ResourceTemplateRegistry {
    private var templates: [AnyMCPResourceTemplateHandler] = []

    public init() {}

    public func register(_ handler: some MCPResourceTemplateHandler) {
        templates.append(AnyMCPResourceTemplateHandler(handler))
    }

    public func list() -> [ResourceTemplate] {
        templates.map { $0.resourceTemplate }
    }

    public func findMatch(uri: String) -> (handler: AnyMCPResourceTemplateHandler, parameters: [String: String])? {
        for template in templates {
            if let params = template.matches(uri: uri) {
                return (template, params)
            }
        }
        return nil
    }

    public func read(uri: String) async throws -> [ResourceContents]? {
        guard let match = findMatch(uri: uri) else {
            return nil
        }
        return try await match.handler.read(uri: uri, parameters: match.parameters)
    }
}

/// A simple URI template matcher supporting {param} syntax
public struct SimpleTemplateResourceHandler: MCPResourceTemplateHandler {
    public let uriTemplate: String
    public let name: String
    public let description: String?
    public let mimeType: String?
    private let handler: @Sendable (String, [String: String]) async throws -> [ResourceContents]

    private let pattern: NSRegularExpression?
    private let parameterNames: [String]

    public init(
        uriTemplate: String,
        name: String,
        description: String? = nil,
        mimeType: String? = nil,
        handler: @escaping @Sendable (String, [String: String]) async throws -> [ResourceContents]
    ) {
        self.uriTemplate = uriTemplate
        self.name = name
        self.description = description
        self.mimeType = mimeType
        self.handler = handler

        // Parse template to extract parameter names and create regex
        var paramNames: [String] = []
        var regexPattern = "^"
        var remaining = uriTemplate[...]

        while let openBrace = remaining.firstIndex(of: "{") {
            // Add literal part before the brace
            let literal = String(remaining[..<openBrace])
            regexPattern += NSRegularExpression.escapedPattern(for: literal)

            remaining = remaining[remaining.index(after: openBrace)...]

            if let closeBrace = remaining.firstIndex(of: "}") {
                let paramName = String(remaining[..<closeBrace])
                paramNames.append(paramName)
                regexPattern += "([^/]+)"
                remaining = remaining[remaining.index(after: closeBrace)...]
            }
        }

        // Add remaining literal
        regexPattern += NSRegularExpression.escapedPattern(for: String(remaining))
        regexPattern += "$"

        self.parameterNames = paramNames
        self.pattern = try? NSRegularExpression(pattern: regexPattern)
    }

    public func matches(uri: String) -> [String: String]? {
        guard let pattern = pattern else { return nil }

        let range = NSRange(uri.startIndex..., in: uri)
        guard let match = pattern.firstMatch(in: uri, range: range) else {
            return nil
        }

        var params: [String: String] = [:]
        for (index, name) in parameterNames.enumerated() {
            let groupRange = match.range(at: index + 1)
            if groupRange.location != NSNotFound,
               let swiftRange = Range(groupRange, in: uri) {
                params[name] = String(uri[swiftRange])
            }
        }
        return params
    }

    public func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents] {
        try await handler(uri, parameters)
    }
}
