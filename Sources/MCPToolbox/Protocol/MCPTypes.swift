import Foundation

public struct Implementation: Codable, Sendable {
    public let name: String
    public let version: String

    public init(name: String, version: String) {
        self.name = name
        self.version = version
    }
}

public struct InitializeParams: Codable, Sendable {
    public let protocolVersion: String
    public let capabilities: ClientCapabilities
    public let clientInfo: Implementation

    public init(
        protocolVersion: String = MCPProtocolVersion.current.rawValue,
        capabilities: ClientCapabilities,
        clientInfo: Implementation
    ) {
        self.protocolVersion = protocolVersion
        self.capabilities = capabilities
        self.clientInfo = clientInfo
    }
}

public struct InitializeResult: Codable, Sendable {
    public let protocolVersion: String
    public let capabilities: ServerCapabilities
    public let serverInfo: Implementation
    public let instructions: String?

    public init(
        protocolVersion: String = MCPProtocolVersion.current.rawValue,
        capabilities: ServerCapabilities,
        serverInfo: Implementation,
        instructions: String? = nil
    ) {
        self.protocolVersion = protocolVersion
        self.capabilities = capabilities
        self.serverInfo = serverInfo
        self.instructions = instructions
    }
}

public struct InitializedParams: Codable, Sendable {
    public init() {}
}

public struct PingParams: Codable, Sendable {
    public init() {}
}

public struct EmptyResult: Codable, Sendable {
    public init() {}
}

public struct Tool: Codable, Sendable {
    public let name: String
    public let description: String?
    public let inputSchema: JSONSchema

    public init(name: String, description: String? = nil, inputSchema: JSONSchema) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

public struct ListToolsParams: Codable, Sendable {
    public let cursor: String?

    public init(cursor: String? = nil) {
        self.cursor = cursor
    }
}

public struct ListToolsResult: Codable, Sendable {
    public let tools: [Tool]
    public let nextCursor: String?

    public init(tools: [Tool], nextCursor: String? = nil) {
        self.tools = tools
        self.nextCursor = nextCursor
    }
}

public struct CallToolParams: Codable, Sendable {
    public let name: String
    public let arguments: [String: JSONValue]?

    public init(name: String, arguments: [String: JSONValue]? = nil) {
        self.name = name
        self.arguments = arguments
    }
}

public struct CallToolResult: Codable, Sendable {
    public let content: [Content]
    public let isError: Bool?

    public init(content: [Content], isError: Bool? = nil) {
        self.content = content
        self.isError = isError
    }

    public static func text(_ text: String) -> CallToolResult {
        CallToolResult(content: [.text(TextContent(text: text))])
    }

    public static func error(_ message: String) -> CallToolResult {
        CallToolResult(content: [.text(TextContent(text: message))], isError: true)
    }
}

public enum Content: Codable, Sendable {
    case text(TextContent)
    case image(ImageContent)
    case resource(EmbeddedResource)

    private enum CodingKeys: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)

        switch type {
        case "text":
            self = .text(try TextContent(from: decoder))
        case "image":
            self = .image(try ImageContent(from: decoder))
        case "resource":
            self = .resource(try EmbeddedResource(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unknown content type: \(type)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .text(let content):
            try content.encode(to: encoder)
        case .image(let content):
            try content.encode(to: encoder)
        case .resource(let content):
            try content.encode(to: encoder)
        }
    }
}

public struct TextContent: Codable, Sendable {
    public let type: String
    public let text: String
    public let annotations: Annotations?

    public init(text: String, annotations: Annotations? = nil) {
        self.type = "text"
        self.text = text
        self.annotations = annotations
    }
}

public struct ImageContent: Codable, Sendable {
    public let type: String
    public let data: String
    public let mimeType: String
    public let annotations: Annotations?

    public init(data: String, mimeType: String, annotations: Annotations? = nil) {
        self.type = "image"
        self.data = data
        self.mimeType = mimeType
        self.annotations = annotations
    }
}

public struct EmbeddedResource: Codable, Sendable {
    public let type: String
    public let resource: ResourceContents
    public let annotations: Annotations?

    public init(resource: ResourceContents, annotations: Annotations? = nil) {
        self.type = "resource"
        self.resource = resource
        self.annotations = annotations
    }
}

public struct Annotations: Codable, Sendable {
    public let audience: [Role]?
    public let priority: Double?

    public init(audience: [Role]? = nil, priority: Double? = nil) {
        self.audience = audience
        self.priority = priority
    }
}

public enum Role: String, Codable, Sendable {
    case user
    case assistant
}

public struct Resource: Codable, Sendable {
    public let uri: String
    public let name: String
    public let description: String?
    public let mimeType: String?
    public let size: Int?

    public init(
        uri: String,
        name: String,
        description: String? = nil,
        mimeType: String? = nil,
        size: Int? = nil
    ) {
        self.uri = uri
        self.name = name
        self.description = description
        self.mimeType = mimeType
        self.size = size
    }
}

public struct ResourceTemplate: Codable, Sendable {
    public let uriTemplate: String
    public let name: String
    public let description: String?
    public let mimeType: String?

    public init(
        uriTemplate: String,
        name: String,
        description: String? = nil,
        mimeType: String? = nil
    ) {
        self.uriTemplate = uriTemplate
        self.name = name
        self.description = description
        self.mimeType = mimeType
    }
}

public struct ListResourcesParams: Codable, Sendable {
    public let cursor: String?

    public init(cursor: String? = nil) {
        self.cursor = cursor
    }
}

public struct ListResourcesResult: Codable, Sendable {
    public let resources: [Resource]
    public let nextCursor: String?

    public init(resources: [Resource], nextCursor: String? = nil) {
        self.resources = resources
        self.nextCursor = nextCursor
    }
}

public struct ListResourceTemplatesResult: Codable, Sendable {
    public let resourceTemplates: [ResourceTemplate]
    public let nextCursor: String?

    public init(resourceTemplates: [ResourceTemplate], nextCursor: String? = nil) {
        self.resourceTemplates = resourceTemplates
        self.nextCursor = nextCursor
    }
}

public struct ReadResourceParams: Codable, Sendable {
    public let uri: String

    public init(uri: String) {
        self.uri = uri
    }
}

public struct ReadResourceResult: Codable, Sendable {
    public let contents: [ResourceContents]

    public init(contents: [ResourceContents]) {
        self.contents = contents
    }
}

public enum ResourceContents: Codable, Sendable {
    case text(TextResourceContents)
    case blob(BlobResourceContents)

    private enum CodingKeys: String, CodingKey {
        case uri
        case mimeType
        case text
        case blob
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if container.contains(.text) {
            self = .text(try TextResourceContents(from: decoder))
        } else if container.contains(.blob) {
            self = .blob(try BlobResourceContents(from: decoder))
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "ResourceContents must have either text or blob"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .text(let content):
            try content.encode(to: encoder)
        case .blob(let content):
            try content.encode(to: encoder)
        }
    }
}

public struct TextResourceContents: Codable, Sendable {
    public let uri: String
    public let mimeType: String?
    public let text: String

    public init(uri: String, mimeType: String? = nil, text: String) {
        self.uri = uri
        self.mimeType = mimeType
        self.text = text
    }
}

public struct BlobResourceContents: Codable, Sendable {
    public let uri: String
    public let mimeType: String?
    public let blob: String

    public init(uri: String, mimeType: String? = nil, blob: String) {
        self.uri = uri
        self.mimeType = mimeType
        self.blob = blob
    }
}

public struct Prompt: Codable, Sendable {
    public let name: String
    public let description: String?
    public let arguments: [PromptArgument]?

    public init(name: String, description: String? = nil, arguments: [PromptArgument]? = nil) {
        self.name = name
        self.description = description
        self.arguments = arguments
    }
}

public struct PromptArgument: Codable, Sendable {
    public let name: String
    public let description: String?
    public let required: Bool?

    public init(name: String, description: String? = nil, required: Bool? = nil) {
        self.name = name
        self.description = description
        self.required = required
    }
}

public struct ListPromptsParams: Codable, Sendable {
    public let cursor: String?

    public init(cursor: String? = nil) {
        self.cursor = cursor
    }
}

public struct ListPromptsResult: Codable, Sendable {
    public let prompts: [Prompt]
    public let nextCursor: String?

    public init(prompts: [Prompt], nextCursor: String? = nil) {
        self.prompts = prompts
        self.nextCursor = nextCursor
    }
}

public struct GetPromptParams: Codable, Sendable {
    public let name: String
    public let arguments: [String: String]?

    public init(name: String, arguments: [String: String]? = nil) {
        self.name = name
        self.arguments = arguments
    }
}

public struct GetPromptResult: Codable, Sendable {
    public let description: String?
    public let messages: [PromptMessage]

    public init(description: String? = nil, messages: [PromptMessage]) {
        self.description = description
        self.messages = messages
    }
}

public struct PromptMessage: Codable, Sendable {
    public let role: Role
    public let content: PromptContent

    public init(role: Role, content: PromptContent) {
        self.role = role
        self.content = content
    }
}

public enum PromptContent: Codable, Sendable {
    case text(TextContent)
    case image(ImageContent)
    case resource(EmbeddedResource)

    private enum CodingKeys: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)

        switch type {
        case "text":
            self = .text(try TextContent(from: decoder))
        case "image":
            self = .image(try ImageContent(from: decoder))
        case "resource":
            self = .resource(try EmbeddedResource(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unknown content type: \(type)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .text(let content):
            try content.encode(to: encoder)
        case .image(let content):
            try content.encode(to: encoder)
        case .resource(let content):
            try content.encode(to: encoder)
        }
    }
}

public struct CancelledParams: Codable, Sendable {
    public let requestId: RequestID
    public let reason: String?

    public init(requestId: RequestID, reason: String? = nil) {
        self.requestId = requestId
        self.reason = reason
    }
}

public struct ProgressParams: Codable, Sendable {
    public let progressToken: ProgressToken
    public let progress: Double
    public let total: Double?
    public let message: String?

    public init(progressToken: ProgressToken, progress: Double, total: Double? = nil, message: String? = nil) {
        self.progressToken = progressToken
        self.progress = progress
        self.total = total
        self.message = message
    }
}

public enum ProgressToken: Codable, Sendable, Hashable {
    case string(String)
    case int(Int)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else {
            throw DecodingError.typeMismatch(
                ProgressToken.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected String or Int"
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
        }
    }
}

public struct LoggingMessageParams: Codable, Sendable {
    public let level: LoggingLevel
    public let logger: String?
    public let data: JSONValue

    public init(level: LoggingLevel, logger: String? = nil, data: JSONValue) {
        self.level = level
        self.logger = logger
        self.data = data
    }
}

public enum LoggingLevel: String, Codable, Sendable {
    case debug
    case info
    case notice
    case warning
    case error
    case critical
    case alert
    case emergency
}

public struct SetLevelParams: Codable, Sendable {
    public let level: LoggingLevel

    public init(level: LoggingLevel) {
        self.level = level
    }
}

// MARK: - Elicitation

public struct ElicitationCreateParams: Codable, Sendable {
    public let message: String
    public let requestedSchema: JSONSchema

    public init(message: String, requestedSchema: JSONSchema) {
        self.message = message
        self.requestedSchema = requestedSchema
    }
}

public struct ElicitationResult: Codable, Sendable {
    public let action: ElicitationAction
    public let content: JSONValue?

    public init(action: ElicitationAction, content: JSONValue? = nil) {
        self.action = action
        self.content = content
    }
}

public enum ElicitationAction: String, Codable, Sendable {
    case accept
    case decline
    case cancel
}

public enum ElicitationError: Error, LocalizedError {
    case clientDoesNotSupportElicitation
    case noActiveSSEConnection
    case timeout
    case declined
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .clientDoesNotSupportElicitation:
            return "Client does not support elicitation"
        case .noActiveSSEConnection:
            return "No active SSE connection for sending elicitation request"
        case .timeout:
            return "Elicitation request timed out"
        case .declined:
            return "User declined the elicitation request"
        case .cancelled:
            return "User cancelled the elicitation request"
        }
    }
}
