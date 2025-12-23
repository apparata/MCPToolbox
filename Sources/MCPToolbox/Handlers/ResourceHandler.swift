import Foundation

/// A protocol for implementing MCP resources.
///
/// Resources are static data that clients can read via the `resources/read` method.
/// Implement this protocol to expose data from your server.
///
/// ## Example
///
/// ```swift
/// struct ConfigResource: MCPResourceHandler {
///     let uri = "config://app"
///     let name = "Application Configuration"
///     let description: String? = "Current application settings"
///     let mimeType: String? = "application/json"
///
///     func read() async throws -> [ResourceContents] {
///         let config = try await loadConfiguration()
///         return [.text(TextResourceContents(uri: uri, mimeType: mimeType, text: config))]
///     }
/// }
/// ```
public protocol MCPResourceHandler: Sendable {
    /// The unique URI identifying this resource.
    var uri: String { get }

    /// A human-readable name for the resource.
    var name: String { get }

    /// An optional description of the resource.
    var description: String? { get }

    /// The MIME type of the resource content.
    var mimeType: String? { get }

    /// Reads the resource contents.
    ///
    /// - Returns: An array of resource contents.
    /// - Throws: An error if reading fails.
    func read() async throws -> [ResourceContents]
}

/// A type-erased wrapper for resource handlers.
///
/// This struct allows storing heterogeneous resource handlers in a collection
/// while preserving their functionality.
public struct AnyMCPResourceHandler: Sendable {
    private let _uri: @Sendable () -> String
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String?
    private let _mimeType: @Sendable () -> String?
    private let _read: @Sendable () async throws -> [ResourceContents]

    /// Creates a type-erased wrapper for a resource handler.
    ///
    /// - Parameter handler: The resource handler to wrap.
    public init<T: MCPResourceHandler>(_ handler: T) {
        self._uri = { handler.uri }
        self._name = { handler.name }
        self._description = { handler.description }
        self._mimeType = { handler.mimeType }
        self._read = { try await handler.read() }
    }

    /// The unique URI identifying this resource.
    public var uri: String { _uri() }

    /// A human-readable name for the resource.
    public var name: String { _name() }

    /// An optional description of the resource.
    public var description: String? { _description() }

    /// The MIME type of the resource content.
    public var mimeType: String? { _mimeType() }

    /// Reads the resource contents.
    ///
    /// - Returns: An array of resource contents.
    /// - Throws: An error if reading fails.
    public func read() async throws -> [ResourceContents] {
        try await _read()
    }

    /// The resource definition for listing purposes.
    public var resource: Resource {
        Resource(uri: uri, name: name, description: description, mimeType: mimeType)
    }
}

/// An actor that manages resource registration and reading.
///
/// The registry maintains a collection of resources and provides methods for
/// registering, listing, and reading resources.
public actor ResourceRegistry {
    private var resources: [String: AnyMCPResourceHandler] = [:]

    /// Creates a new empty resource registry.
    public init() {}

    /// Registers a resource handler.
    ///
    /// If a resource with the same URI already exists, it will be replaced.
    ///
    /// - Parameter handler: The resource handler to register.
    public func register(_ handler: some MCPResourceHandler) {
        resources[handler.uri] = AnyMCPResourceHandler(handler)
    }

    /// Unregisters a resource by URI.
    ///
    /// - Parameter uri: The URI of the resource to unregister.
    public func unregister(uri: String) {
        resources.removeValue(forKey: uri)
    }

    /// Gets a resource handler by URI.
    ///
    /// - Parameter uri: The URI of the resource.
    /// - Returns: The resource handler, or `nil` if not found.
    public func get(uri: String) -> AnyMCPResourceHandler? {
        resources[uri]
    }

    /// Lists all registered resources.
    ///
    /// - Returns: An array of resource definitions.
    public func list() -> [Resource] {
        resources.values.map { $0.resource }
    }

    /// Reads a resource by URI.
    ///
    /// - Parameter uri: The URI of the resource to read.
    /// - Returns: The resource contents.
    /// - Throws: ``ResourceError/notFound(uri:)`` if the resource doesn't exist.
    public func read(uri: String) async throws -> [ResourceContents] {
        guard let handler = resources[uri] else {
            throw ResourceError.notFound(uri: uri)
        }
        return try await handler.read()
    }
}

/// Errors that can occur during resource operations.
public enum ResourceError: Error, LocalizedError {
    /// The requested resource was not found.
    case notFound(uri: String)

    /// Reading the resource failed.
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

/// A resource handler that wraps a closure.
///
/// Use this for simple resources that can be defined inline without creating a separate type.
///
/// ## Example
///
/// ```swift
/// let statusResource = ClosureResourceHandler(
///     uri: "status://server",
///     name: "Server Status",
///     mimeType: "application/json"
/// ) {
///     return [.text(TextResourceContents(uri: "status://server", text: "{\"status\": \"ok\"}"))]
/// }
/// ```
public struct ClosureResourceHandler: MCPResourceHandler {
    /// The unique URI identifying this resource.
    public let uri: String

    /// A human-readable name for the resource.
    public let name: String

    /// An optional description of the resource.
    public let description: String?

    /// The MIME type of the resource content.
    public let mimeType: String?

    private let handler: @Sendable () async throws -> [ResourceContents]

    /// Creates a closure-based resource handler.
    ///
    /// - Parameters:
    ///   - uri: The unique URI for the resource.
    ///   - name: A human-readable name.
    ///   - description: An optional description.
    ///   - mimeType: The MIME type of the content.
    ///   - handler: The closure to execute when reading the resource.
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

/// A resource handler that returns static text content.
///
/// Use this for simple resources with content that doesn't change.
///
/// ## Example
///
/// ```swift
/// let helpResource = StaticTextResource(
///     uri: "help://commands",
///     name: "Help",
///     mimeType: "text/markdown",
///     text: "# Available Commands\n\n- help: Show this message"
/// )
/// ```
public struct StaticTextResource: MCPResourceHandler {
    /// The unique URI identifying this resource.
    public let uri: String

    /// A human-readable name for the resource.
    public let name: String

    /// An optional description of the resource.
    public let description: String?

    /// The MIME type of the resource content.
    public let mimeType: String?

    private let text: String

    /// Creates a static text resource.
    ///
    /// - Parameters:
    ///   - uri: The unique URI for the resource.
    ///   - name: A human-readable name.
    ///   - description: An optional description.
    ///   - mimeType: The MIME type. Defaults to `"text/plain"`.
    ///   - text: The static text content.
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

/// A protocol for implementing MCP resource templates.
///
/// Resource templates are dynamic resources with URI patterns containing placeholders.
/// Clients can read them by providing URIs that match the template pattern.
///
/// ## Example
///
/// ```swift
/// struct UserProfileTemplate: MCPResourceTemplateHandler {
///     let uriTemplate = "user://{userId}/profile"
///     let name = "User Profile"
///     let description: String? = "Get user profile by ID"
///     let mimeType: String? = "application/json"
///
///     func matches(uri: String) -> [String: String]? {
///         // Return extracted parameters if URI matches, nil otherwise
///     }
///
///     func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents] {
///         let userId = parameters["userId"]!
///         let profile = try await fetchProfile(userId)
///         return [.text(TextResourceContents(uri: uri, text: profile))]
///     }
/// }
/// ```
public protocol MCPResourceTemplateHandler: Sendable {
    /// The URI template pattern with `{parameter}` placeholders.
    var uriTemplate: String { get }

    /// A human-readable name for the resource template.
    var name: String { get }

    /// An optional description of the resource template.
    var description: String? { get }

    /// The MIME type of the resource content.
    var mimeType: String? { get }

    /// Checks if a URI matches this template and extracts parameters.
    ///
    /// - Parameter uri: The URI to check.
    /// - Returns: A dictionary of extracted parameters, or `nil` if no match.
    func matches(uri: String) -> [String: String]?

    /// Reads the resource for the given URI and parameters.
    ///
    /// - Parameters:
    ///   - uri: The requested URI.
    ///   - parameters: The extracted template parameters.
    /// - Returns: The resource contents.
    /// - Throws: An error if reading fails.
    func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents]
}

/// A type-erased wrapper for resource template handlers.
public struct AnyMCPResourceTemplateHandler: Sendable {
    private let _uriTemplate: @Sendable () -> String
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String?
    private let _mimeType: @Sendable () -> String?
    private let _matches: @Sendable (String) -> [String: String]?
    private let _read: @Sendable (String, [String: String]) async throws -> [ResourceContents]

    /// Creates a type-erased wrapper for a resource template handler.
    ///
    /// - Parameter handler: The resource template handler to wrap.
    public init<T: MCPResourceTemplateHandler>(_ handler: T) {
        self._uriTemplate = { handler.uriTemplate }
        self._name = { handler.name }
        self._description = { handler.description }
        self._mimeType = { handler.mimeType }
        self._matches = { handler.matches(uri: $0) }
        self._read = { try await handler.read(uri: $0, parameters: $1) }
    }

    /// The URI template pattern.
    public var uriTemplate: String { _uriTemplate() }

    /// A human-readable name.
    public var name: String { _name() }

    /// An optional description.
    public var description: String? { _description() }

    /// The MIME type.
    public var mimeType: String? { _mimeType() }

    /// Checks if a URI matches this template.
    ///
    /// - Parameter uri: The URI to check.
    /// - Returns: Extracted parameters, or `nil` if no match.
    public func matches(uri: String) -> [String: String]? {
        _matches(uri)
    }

    /// Reads the resource.
    ///
    /// - Parameters:
    ///   - uri: The requested URI.
    ///   - parameters: The extracted parameters.
    /// - Returns: The resource contents.
    public func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents] {
        try await _read(uri, parameters)
    }

    /// The resource template definition for listing purposes.
    public var resourceTemplate: ResourceTemplate {
        ResourceTemplate(uriTemplate: uriTemplate, name: name, description: description, mimeType: mimeType)
    }
}

/// An actor that manages resource template registration and matching.
public actor ResourceTemplateRegistry {
    private var templates: [AnyMCPResourceTemplateHandler] = []

    /// Creates a new empty resource template registry.
    public init() {}

    /// Registers a resource template handler.
    ///
    /// - Parameter handler: The resource template handler to register.
    public func register(_ handler: some MCPResourceTemplateHandler) {
        templates.append(AnyMCPResourceTemplateHandler(handler))
    }

    /// Lists all registered resource templates.
    ///
    /// - Returns: An array of resource template definitions.
    public func list() -> [ResourceTemplate] {
        templates.map { $0.resourceTemplate }
    }

    /// Finds a template that matches the given URI.
    ///
    /// - Parameter uri: The URI to match.
    /// - Returns: The matching handler and extracted parameters, or `nil` if no match.
    public func findMatch(uri: String) -> (handler: AnyMCPResourceTemplateHandler, parameters: [String: String])? {
        for template in templates {
            if let params = template.matches(uri: uri) {
                return (template, params)
            }
        }
        return nil
    }

    /// Reads a resource by URI using template matching.
    ///
    /// - Parameter uri: The URI to read.
    /// - Returns: The resource contents, or `nil` if no template matches.
    public func read(uri: String) async throws -> [ResourceContents]? {
        guard let match = findMatch(uri: uri) else {
            return nil
        }
        return try await match.handler.read(uri: uri, parameters: match.parameters)
    }
}

/// A simple URI template handler supporting `{param}` syntax.
///
/// This handler automatically parses URI templates with `{parameter}` placeholders
/// and matches incoming URIs against them.
///
/// ## Example
///
/// ```swift
/// let handler = SimpleTemplateResourceHandler(
///     uriTemplate: "docs://{topic}",
///     name: "Documentation"
/// ) { uri, params in
///     let topic = params["topic"]!
///     let docs = loadDocs(for: topic)
///     return [.text(TextResourceContents(uri: uri, text: docs))]
/// }
/// ```
public struct SimpleTemplateResourceHandler: MCPResourceTemplateHandler {
    /// The URI template pattern.
    public let uriTemplate: String

    /// A human-readable name.
    public let name: String

    /// An optional description.
    public let description: String?

    /// The MIME type.
    public let mimeType: String?

    private let handler: @Sendable (String, [String: String]) async throws -> [ResourceContents]

    private let pattern: NSRegularExpression?
    private let parameterNames: [String]

    /// Creates a simple template resource handler.
    ///
    /// - Parameters:
    ///   - uriTemplate: The URI template with `{param}` placeholders.
    ///   - name: A human-readable name.
    ///   - description: An optional description.
    ///   - mimeType: The MIME type of the content.
    ///   - handler: The closure to execute when reading.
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
