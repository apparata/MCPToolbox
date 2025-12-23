import Foundation

// MARK: - Server Capabilities

/// Capabilities that the server declares to the client.
///
/// Server capabilities inform the client about which features the server supports.
/// They are sent in response to the `initialize` request.
public struct ServerCapabilities: Codable, Sendable {
    /// Experimental or custom capabilities.
    public var experimental: [String: JSONValue]?

    /// Whether the server supports logging.
    public var logging: LoggingCapability?

    /// Whether the server supports completions.
    public var completions: CompletionsCapability?

    /// Whether the server supports prompts.
    public var prompts: PromptsCapability?

    /// Whether the server supports resources.
    public var resources: ResourcesCapability?

    /// Whether the server supports tools.
    public var tools: ToolsCapability?

    /// Creates server capabilities.
    ///
    /// - Parameters:
    ///   - experimental: Optional experimental capabilities.
    ///   - logging: Optional logging capability.
    ///   - completions: Optional completions capability.
    ///   - prompts: Optional prompts capability.
    ///   - resources: Optional resources capability.
    ///   - tools: Optional tools capability.
    public init(
        experimental: [String: JSONValue]? = nil,
        logging: LoggingCapability? = nil,
        completions: CompletionsCapability? = nil,
        prompts: PromptsCapability? = nil,
        resources: ResourcesCapability? = nil,
        tools: ToolsCapability? = nil
    ) {
        self.experimental = experimental
        self.logging = logging
        self.completions = completions
        self.prompts = prompts
        self.resources = resources
        self.tools = tools
    }
}

/// Indicates the server supports logging.
public struct LoggingCapability: Codable, Sendable {
    /// Creates a logging capability.
    public init() {}
}

/// Indicates the server supports completions.
public struct CompletionsCapability: Codable, Sendable {
    /// Creates a completions capability.
    public init() {}
}

/// Capability for prompts support.
public struct PromptsCapability: Codable, Sendable {
    /// Whether the server can notify when the prompt list changes.
    public var listChanged: Bool?

    /// Creates a prompts capability.
    ///
    /// - Parameter listChanged: Whether list change notifications are supported.
    public init(listChanged: Bool? = nil) {
        self.listChanged = listChanged
    }
}

/// Capability for resources support.
public struct ResourcesCapability: Codable, Sendable {
    /// Whether resource subscriptions are supported.
    public var subscribe: Bool?

    /// Whether the server can notify when the resource list changes.
    public var listChanged: Bool?

    /// Creates a resources capability.
    ///
    /// - Parameters:
    ///   - subscribe: Whether subscriptions are supported.
    ///   - listChanged: Whether list change notifications are supported.
    public init(subscribe: Bool? = nil, listChanged: Bool? = nil) {
        self.subscribe = subscribe
        self.listChanged = listChanged
    }
}

/// Capability for tools support.
public struct ToolsCapability: Codable, Sendable {
    /// Whether the server can notify when the tool list changes.
    public var listChanged: Bool?

    /// Creates a tools capability.
    ///
    /// - Parameter listChanged: Whether list change notifications are supported.
    public init(listChanged: Bool? = nil) {
        self.listChanged = listChanged
    }
}

// MARK: - Client Capabilities

/// Capabilities that the client declares to the server.
///
/// Client capabilities inform the server about which features the client supports.
/// They are sent in the `initialize` request.
public struct ClientCapabilities: Codable, Sendable {
    /// Experimental or custom capabilities.
    public var experimental: [String: JSONValue]?

    /// Whether the client supports sampling.
    public var sampling: SamplingCapability?

    /// Whether the client supports roots.
    public var roots: RootsCapability?

    /// Whether the client supports elicitation.
    public var elicitation: ElicitationCapability?

    /// Creates client capabilities.
    ///
    /// - Parameters:
    ///   - experimental: Optional experimental capabilities.
    ///   - sampling: Optional sampling capability.
    ///   - roots: Optional roots capability.
    ///   - elicitation: Optional elicitation capability.
    public init(
        experimental: [String: JSONValue]? = nil,
        sampling: SamplingCapability? = nil,
        roots: RootsCapability? = nil,
        elicitation: ElicitationCapability? = nil
    ) {
        self.experimental = experimental
        self.sampling = sampling
        self.roots = roots
        self.elicitation = elicitation
    }
}

/// Indicates the client supports sampling.
public struct SamplingCapability: Codable, Sendable {
    /// Creates a sampling capability.
    public init() {}
}

/// Capability for roots support.
public struct RootsCapability: Codable, Sendable {
    /// Whether the client can notify when the roots list changes.
    public var listChanged: Bool?

    /// Creates a roots capability.
    ///
    /// - Parameter listChanged: Whether list change notifications are supported.
    public init(listChanged: Bool? = nil) {
        self.listChanged = listChanged
    }
}

/// Indicates the client supports elicitation.
///
/// Elicitation allows the server to request user input from the client
/// during tool execution.
public struct ElicitationCapability: Codable, Sendable {
    /// Creates an elicitation capability.
    public init() {}
}
