import Foundation

public struct ServerCapabilities: Codable, Sendable {
    public var experimental: [String: JSONValue]?
    public var logging: LoggingCapability?
    public var completions: CompletionsCapability?
    public var prompts: PromptsCapability?
    public var resources: ResourcesCapability?
    public var tools: ToolsCapability?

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

public struct LoggingCapability: Codable, Sendable {
    public init() {}
}

public struct CompletionsCapability: Codable, Sendable {
    public init() {}
}

public struct PromptsCapability: Codable, Sendable {
    public var listChanged: Bool?

    public init(listChanged: Bool? = nil) {
        self.listChanged = listChanged
    }
}

public struct ResourcesCapability: Codable, Sendable {
    public var subscribe: Bool?
    public var listChanged: Bool?

    public init(subscribe: Bool? = nil, listChanged: Bool? = nil) {
        self.subscribe = subscribe
        self.listChanged = listChanged
    }
}

public struct ToolsCapability: Codable, Sendable {
    public var listChanged: Bool?

    public init(listChanged: Bool? = nil) {
        self.listChanged = listChanged
    }
}

public struct ClientCapabilities: Codable, Sendable {
    public var experimental: [String: JSONValue]?
    public var sampling: SamplingCapability?
    public var roots: RootsCapability?
    public var elicitation: ElicitationCapability?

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

public struct SamplingCapability: Codable, Sendable {
    public init() {}
}

public struct RootsCapability: Codable, Sendable {
    public var listChanged: Bool?

    public init(listChanged: Bool? = nil) {
        self.listChanged = listChanged
    }
}

public struct ElicitationCapability: Codable, Sendable {
    public init() {}
}
