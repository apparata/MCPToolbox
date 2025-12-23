import Foundation

// MARK: - Implementation Info

/// Information about an MCP client or server implementation.
///
/// This struct is used during initialization to identify the connecting client
/// and the responding server.
public struct Implementation: Codable, Sendable {
    /// The name of the implementation.
    public let name: String

    /// The version string of the implementation.
    public let version: String

    /// Creates implementation information.
    ///
    /// - Parameters:
    ///   - name: The name of the implementation.
    ///   - version: The version string.
    public init(name: String, version: String) {
        self.name = name
        self.version = version
    }
}

// MARK: - Initialization

/// Parameters sent by the client during the `initialize` request.
///
/// The client sends this to start the MCP handshake, providing information
/// about itself and its supported capabilities.
public struct InitializeParams: Codable, Sendable {
    /// The MCP protocol version the client wants to use.
    public let protocolVersion: String

    /// The capabilities supported by the client.
    public let capabilities: ClientCapabilities

    /// Information about the client implementation.
    public let clientInfo: Implementation

    /// Creates initialization parameters.
    ///
    /// - Parameters:
    ///   - protocolVersion: The protocol version. Defaults to the current version.
    ///   - capabilities: The client's supported capabilities.
    ///   - clientInfo: Information about the client.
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

/// The result returned by the server in response to `initialize`.
///
/// Contains the server's capabilities and information for the client.
public struct InitializeResult: Codable, Sendable {
    /// The MCP protocol version the server is using.
    public let protocolVersion: String

    /// The capabilities supported by the server.
    public let capabilities: ServerCapabilities

    /// Information about the server implementation.
    public let serverInfo: Implementation

    /// Optional instructions for the client on how to use the server.
    public let instructions: String?

    /// Creates an initialization result.
    ///
    /// - Parameters:
    ///   - protocolVersion: The protocol version. Defaults to the current version.
    ///   - capabilities: The server's capabilities.
    ///   - serverInfo: Information about the server.
    ///   - instructions: Optional usage instructions.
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

/// Parameters for the `initialized` notification.
///
/// Sent by the client after receiving the initialization result to signal
/// that it's ready to proceed.
public struct InitializedParams: Codable, Sendable {
    /// Creates empty initialized parameters.
    public init() {}
}

/// Parameters for the `ping` request.
///
/// Used to check if the server is still responsive.
public struct PingParams: Codable, Sendable {
    /// Creates empty ping parameters.
    public init() {}
}

/// An empty result type for methods that don't return data.
public struct EmptyResult: Codable, Sendable {
    /// Creates an empty result.
    public init() {}
}

// MARK: - Tools

/// A tool definition that describes a callable function.
///
/// Tools are functions that clients can invoke via the `tools/call` method.
/// Each tool has a name, description, and JSON schema describing its inputs.
public struct Tool: Codable, Sendable {
    /// The unique name of the tool.
    public let name: String

    /// A human-readable description of what the tool does.
    public let description: String?

    /// JSON schema describing the expected input arguments.
    public let inputSchema: JSONSchema

    /// Creates a tool definition.
    ///
    /// - Parameters:
    ///   - name: The unique name of the tool.
    ///   - description: An optional description.
    ///   - inputSchema: The JSON schema for input arguments.
    public init(name: String, description: String? = nil, inputSchema: JSONSchema) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

/// Parameters for the `tools/list` request.
public struct ListToolsParams: Codable, Sendable {
    /// Optional cursor for pagination.
    public let cursor: String?

    /// Creates list tools parameters.
    ///
    /// - Parameter cursor: Optional pagination cursor.
    public init(cursor: String? = nil) {
        self.cursor = cursor
    }
}

/// Result of the `tools/list` request.
public struct ListToolsResult: Codable, Sendable {
    /// The list of available tools.
    public let tools: [Tool]

    /// Cursor for fetching the next page, if more tools exist.
    public let nextCursor: String?

    /// Creates a list tools result.
    ///
    /// - Parameters:
    ///   - tools: The array of tools.
    ///   - nextCursor: Optional cursor for pagination.
    public init(tools: [Tool], nextCursor: String? = nil) {
        self.tools = tools
        self.nextCursor = nextCursor
    }
}

/// Parameters for the `tools/call` request.
public struct CallToolParams: Codable, Sendable {
    /// The name of the tool to call.
    public let name: String

    /// The arguments to pass to the tool.
    public let arguments: [String: JSONValue]?

    /// Creates call tool parameters.
    ///
    /// - Parameters:
    ///   - name: The name of the tool.
    ///   - arguments: Optional arguments dictionary.
    public init(name: String, arguments: [String: JSONValue]? = nil) {
        self.name = name
        self.arguments = arguments
    }
}

/// Result of a `tools/call` request.
///
/// Contains the content produced by the tool and an optional error flag.
public struct CallToolResult: Codable, Sendable {
    /// The content returned by the tool.
    public let content: [Content]

    /// Whether the result represents an error condition.
    public let isError: Bool?

    /// Creates a call tool result.
    ///
    /// - Parameters:
    ///   - content: The array of content items.
    ///   - isError: Optional error flag.
    public init(content: [Content], isError: Bool? = nil) {
        self.content = content
        self.isError = isError
    }

    /// Creates a text result.
    ///
    /// - Parameter text: The text content.
    /// - Returns: A result containing the text.
    public static func text(_ text: String) -> CallToolResult {
        CallToolResult(content: [.text(TextContent(text: text))])
    }

    /// Creates an error result.
    ///
    /// - Parameter message: The error message.
    /// - Returns: A result with the error flag set.
    public static func error(_ message: String) -> CallToolResult {
        CallToolResult(content: [.text(TextContent(text: message))], isError: true)
    }
}

// MARK: - Content Types

/// Content that can be returned by tools or included in prompts.
///
/// Content can be text, images, or embedded resources.
public enum Content: Codable, Sendable {
    /// Text content.
    case text(TextContent)

    /// Image content (base64 encoded).
    case image(ImageContent)

    /// An embedded resource.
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

/// Text content with optional annotations.
public struct TextContent: Codable, Sendable {
    /// The content type identifier, always "text".
    public let type: String

    /// The text content.
    public let text: String

    /// Optional annotations for the content.
    public let annotations: Annotations?

    /// Creates text content.
    ///
    /// - Parameters:
    ///   - text: The text string.
    ///   - annotations: Optional annotations.
    public init(text: String, annotations: Annotations? = nil) {
        self.type = "text"
        self.text = text
        self.annotations = annotations
    }
}

/// Image content with base64-encoded data.
public struct ImageContent: Codable, Sendable {
    /// The content type identifier, always "image".
    public let type: String

    /// Base64-encoded image data.
    public let data: String

    /// The MIME type of the image (e.g., "image/png").
    public let mimeType: String

    /// Optional annotations for the content.
    public let annotations: Annotations?

    /// Creates image content.
    ///
    /// - Parameters:
    ///   - data: Base64-encoded image data.
    ///   - mimeType: The MIME type of the image.
    ///   - annotations: Optional annotations.
    public init(data: String, mimeType: String, annotations: Annotations? = nil) {
        self.type = "image"
        self.data = data
        self.mimeType = mimeType
        self.annotations = annotations
    }
}

/// An embedded resource within content.
public struct EmbeddedResource: Codable, Sendable {
    /// The content type identifier, always "resource".
    public let type: String

    /// The embedded resource contents.
    public let resource: ResourceContents

    /// Optional annotations for the content.
    public let annotations: Annotations?

    /// Creates an embedded resource.
    ///
    /// - Parameters:
    ///   - resource: The resource contents.
    ///   - annotations: Optional annotations.
    public init(resource: ResourceContents, annotations: Annotations? = nil) {
        self.type = "resource"
        self.resource = resource
        self.annotations = annotations
    }
}

/// Annotations that provide hints about content.
public struct Annotations: Codable, Sendable {
    /// The intended audience for the content.
    public let audience: [Role]?

    /// Priority hint (0.0 to 1.0).
    public let priority: Double?

    /// Creates annotations.
    ///
    /// - Parameters:
    ///   - audience: Optional array of intended audience roles.
    ///   - priority: Optional priority value.
    public init(audience: [Role]? = nil, priority: Double? = nil) {
        self.audience = audience
        self.priority = priority
    }
}

/// A role in a conversation.
public enum Role: String, Codable, Sendable {
    /// The user role.
    case user

    /// The assistant role.
    case assistant
}

// MARK: - Resources

/// A resource definition that describes data available for reading.
///
/// Resources are static or dynamic data that clients can read via the
/// `resources/read` method.
public struct Resource: Codable, Sendable {
    /// The unique URI identifying the resource.
    public let uri: String

    /// A human-readable name for the resource.
    public let name: String

    /// An optional description of the resource.
    public let description: String?

    /// The MIME type of the resource content.
    public let mimeType: String?

    /// The size of the resource in bytes, if known.
    public let size: Int?

    /// Creates a resource definition.
    ///
    /// - Parameters:
    ///   - uri: The unique URI.
    ///   - name: A human-readable name.
    ///   - description: Optional description.
    ///   - mimeType: Optional MIME type.
    ///   - size: Optional size in bytes.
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

/// A resource template with a parameterized URI pattern.
///
/// Resource templates allow clients to read dynamic resources by
/// providing URIs that match the template pattern.
public struct ResourceTemplate: Codable, Sendable {
    /// The URI template pattern with `{parameter}` placeholders.
    public let uriTemplate: String

    /// A human-readable name for the template.
    public let name: String

    /// An optional description.
    public let description: String?

    /// The MIME type of resources matching this template.
    public let mimeType: String?

    /// Creates a resource template definition.
    ///
    /// - Parameters:
    ///   - uriTemplate: The URI template pattern.
    ///   - name: A human-readable name.
    ///   - description: Optional description.
    ///   - mimeType: Optional MIME type.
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

/// Parameters for the `resources/list` request.
public struct ListResourcesParams: Codable, Sendable {
    /// Optional cursor for pagination.
    public let cursor: String?

    /// Creates list resources parameters.
    ///
    /// - Parameter cursor: Optional pagination cursor.
    public init(cursor: String? = nil) {
        self.cursor = cursor
    }
}

/// Result of the `resources/list` request.
public struct ListResourcesResult: Codable, Sendable {
    /// The list of available resources.
    public let resources: [Resource]

    /// Cursor for fetching the next page, if more resources exist.
    public let nextCursor: String?

    /// Creates a list resources result.
    ///
    /// - Parameters:
    ///   - resources: The array of resources.
    ///   - nextCursor: Optional cursor for pagination.
    public init(resources: [Resource], nextCursor: String? = nil) {
        self.resources = resources
        self.nextCursor = nextCursor
    }
}

/// Result of the `resources/templates/list` request.
public struct ListResourceTemplatesResult: Codable, Sendable {
    /// The list of available resource templates.
    public let resourceTemplates: [ResourceTemplate]

    /// Cursor for fetching the next page, if more templates exist.
    public let nextCursor: String?

    /// Creates a list resource templates result.
    ///
    /// - Parameters:
    ///   - resourceTemplates: The array of resource templates.
    ///   - nextCursor: Optional cursor for pagination.
    public init(resourceTemplates: [ResourceTemplate], nextCursor: String? = nil) {
        self.resourceTemplates = resourceTemplates
        self.nextCursor = nextCursor
    }
}

/// Parameters for the `resources/read` request.
public struct ReadResourceParams: Codable, Sendable {
    /// The URI of the resource to read.
    public let uri: String

    /// Creates read resource parameters.
    ///
    /// - Parameter uri: The resource URI.
    public init(uri: String) {
        self.uri = uri
    }
}

/// Result of the `resources/read` request.
public struct ReadResourceResult: Codable, Sendable {
    /// The contents of the resource.
    public let contents: [ResourceContents]

    /// Creates a read resource result.
    ///
    /// - Parameter contents: The array of resource contents.
    public init(contents: [ResourceContents]) {
        self.contents = contents
    }
}

/// Contents of a resource, either text or binary blob.
public enum ResourceContents: Codable, Sendable {
    /// Text resource contents.
    case text(TextResourceContents)

    /// Binary blob resource contents.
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

/// Text resource contents.
public struct TextResourceContents: Codable, Sendable {
    /// The URI of the resource.
    public let uri: String

    /// The MIME type of the content.
    public let mimeType: String?

    /// The text content.
    public let text: String

    /// Creates text resource contents.
    ///
    /// - Parameters:
    ///   - uri: The resource URI.
    ///   - mimeType: Optional MIME type.
    ///   - text: The text content.
    public init(uri: String, mimeType: String? = nil, text: String) {
        self.uri = uri
        self.mimeType = mimeType
        self.text = text
    }
}

/// Binary blob resource contents.
public struct BlobResourceContents: Codable, Sendable {
    /// The URI of the resource.
    public let uri: String

    /// The MIME type of the content.
    public let mimeType: String?

    /// Base64-encoded binary data.
    public let blob: String

    /// Creates blob resource contents.
    ///
    /// - Parameters:
    ///   - uri: The resource URI.
    ///   - mimeType: Optional MIME type.
    ///   - blob: Base64-encoded binary data.
    public init(uri: String, mimeType: String? = nil, blob: String) {
        self.uri = uri
        self.mimeType = mimeType
        self.blob = blob
    }
}

// MARK: - Prompts

/// A prompt definition that describes a template for generating messages.
///
/// Prompts are pre-defined templates that clients can retrieve via the
/// `prompts/get` method to generate conversation starters or message templates.
public struct Prompt: Codable, Sendable {
    /// The unique name of the prompt.
    public let name: String

    /// An optional description of what the prompt does.
    public let description: String?

    /// The arguments that this prompt accepts.
    public let arguments: [PromptArgument]?

    /// Creates a prompt definition.
    ///
    /// - Parameters:
    ///   - name: The unique name.
    ///   - description: Optional description.
    ///   - arguments: Optional array of arguments.
    public init(name: String, description: String? = nil, arguments: [PromptArgument]? = nil) {
        self.name = name
        self.description = description
        self.arguments = arguments
    }
}

/// An argument definition for a prompt.
public struct PromptArgument: Codable, Sendable {
    /// The name of the argument.
    public let name: String

    /// An optional description of the argument.
    public let description: String?

    /// Whether this argument is required.
    public let required: Bool?

    /// Creates a prompt argument definition.
    ///
    /// - Parameters:
    ///   - name: The argument name.
    ///   - description: Optional description.
    ///   - required: Whether the argument is required.
    public init(name: String, description: String? = nil, required: Bool? = nil) {
        self.name = name
        self.description = description
        self.required = required
    }
}

/// Parameters for the `prompts/list` request.
public struct ListPromptsParams: Codable, Sendable {
    /// Optional cursor for pagination.
    public let cursor: String?

    /// Creates list prompts parameters.
    ///
    /// - Parameter cursor: Optional pagination cursor.
    public init(cursor: String? = nil) {
        self.cursor = cursor
    }
}

/// Result of the `prompts/list` request.
public struct ListPromptsResult: Codable, Sendable {
    /// The list of available prompts.
    public let prompts: [Prompt]

    /// Cursor for fetching the next page, if more prompts exist.
    public let nextCursor: String?

    /// Creates a list prompts result.
    ///
    /// - Parameters:
    ///   - prompts: The array of prompts.
    ///   - nextCursor: Optional cursor for pagination.
    public init(prompts: [Prompt], nextCursor: String? = nil) {
        self.prompts = prompts
        self.nextCursor = nextCursor
    }
}

/// Parameters for the `prompts/get` request.
public struct GetPromptParams: Codable, Sendable {
    /// The name of the prompt to get.
    public let name: String

    /// Arguments to pass to the prompt.
    public let arguments: [String: String]?

    /// Creates get prompt parameters.
    ///
    /// - Parameters:
    ///   - name: The prompt name.
    ///   - arguments: Optional arguments dictionary.
    public init(name: String, arguments: [String: String]? = nil) {
        self.name = name
        self.arguments = arguments
    }
}

/// Result of the `prompts/get` request.
public struct GetPromptResult: Codable, Sendable {
    /// An optional description of the generated prompt.
    public let description: String?

    /// The generated messages.
    public let messages: [PromptMessage]

    /// Creates a get prompt result.
    ///
    /// - Parameters:
    ///   - description: Optional description.
    ///   - messages: The array of messages.
    public init(description: String? = nil, messages: [PromptMessage]) {
        self.description = description
        self.messages = messages
    }
}

/// A message within a prompt result.
public struct PromptMessage: Codable, Sendable {
    /// The role of the message sender.
    public let role: Role

    /// The content of the message.
    public let content: PromptContent

    /// Creates a prompt message.
    ///
    /// - Parameters:
    ///   - role: The sender's role.
    ///   - content: The message content.
    public init(role: Role, content: PromptContent) {
        self.role = role
        self.content = content
    }
}

/// Content that can appear in a prompt message.
public enum PromptContent: Codable, Sendable {
    /// Text content.
    case text(TextContent)

    /// Image content.
    case image(ImageContent)

    /// Embedded resource content.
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

// MARK: - Notifications

/// Parameters for the `cancelled` notification.
///
/// Sent when a request is cancelled before completion.
public struct CancelledParams: Codable, Sendable {
    /// The ID of the cancelled request.
    public let requestId: RequestID

    /// Optional reason for the cancellation.
    public let reason: String?

    /// Creates cancelled notification parameters.
    ///
    /// - Parameters:
    ///   - requestId: The request ID that was cancelled.
    ///   - reason: Optional reason string.
    public init(requestId: RequestID, reason: String? = nil) {
        self.requestId = requestId
        self.reason = reason
    }
}

/// Parameters for progress notifications.
///
/// Used to report progress on long-running operations.
public struct ProgressParams: Codable, Sendable {
    /// The progress token identifying the operation.
    public let progressToken: ProgressToken

    /// The current progress value.
    public let progress: Double

    /// The total expected value, if known.
    public let total: Double?

    /// An optional progress message.
    public let message: String?

    /// Creates progress parameters.
    ///
    /// - Parameters:
    ///   - progressToken: The progress token.
    ///   - progress: The current progress value.
    ///   - total: Optional total value.
    ///   - message: Optional status message.
    public init(progressToken: ProgressToken, progress: Double, total: Double? = nil, message: String? = nil) {
        self.progressToken = progressToken
        self.progress = progress
        self.total = total
        self.message = message
    }
}

/// A token identifying a progress-tracked operation.
///
/// Can be either a string or an integer.
public enum ProgressToken: Codable, Sendable, Hashable {
    /// A string progress token.
    case string(String)

    /// An integer progress token.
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

// MARK: - Logging

/// Parameters for logging message notifications.
public struct LoggingMessageParams: Codable, Sendable {
    /// The severity level of the log message.
    public let level: LoggingLevel

    /// Optional logger name or category.
    public let logger: String?

    /// The log data.
    public let data: JSONValue

    /// Creates logging message parameters.
    ///
    /// - Parameters:
    ///   - level: The log level.
    ///   - logger: Optional logger name.
    ///   - data: The log data.
    public init(level: LoggingLevel, logger: String? = nil, data: JSONValue) {
        self.level = level
        self.logger = logger
        self.data = data
    }
}

/// Log severity levels.
public enum LoggingLevel: String, Codable, Sendable {
    /// Debug-level messages for development.
    case debug

    /// Informational messages.
    case info

    /// Notable events.
    case notice

    /// Warning conditions.
    case warning

    /// Error conditions.
    case error

    /// Critical conditions.
    case critical

    /// Action must be taken immediately.
    case alert

    /// System is unusable.
    case emergency
}

/// Parameters for setting the logging level.
public struct SetLevelParams: Codable, Sendable {
    /// The new logging level.
    public let level: LoggingLevel

    /// Creates set level parameters.
    ///
    /// - Parameter level: The desired logging level.
    public init(level: LoggingLevel) {
        self.level = level
    }
}

// MARK: - Elicitation

/// Parameters for an elicitation request sent from server to client.
///
/// Elicitation allows the server to request user input during tool execution.
public struct ElicitationCreateParams: Codable, Sendable {
    /// The message to display to the user.
    public let message: String

    /// JSON schema describing the expected response format.
    public let requestedSchema: JSONSchema

    /// Creates elicitation parameters.
    ///
    /// - Parameters:
    ///   - message: The message to show the user.
    ///   - requestedSchema: The expected response schema.
    public init(message: String, requestedSchema: JSONSchema) {
        self.message = message
        self.requestedSchema = requestedSchema
    }
}

/// The result of an elicitation request.
public struct ElicitationResult: Codable, Sendable {
    /// The action taken by the user.
    public let action: ElicitationAction

    /// The user's response content, if accepted.
    public let content: JSONValue?

    /// Creates an elicitation result.
    ///
    /// - Parameters:
    ///   - action: The action taken.
    ///   - content: Optional response content.
    public init(action: ElicitationAction, content: JSONValue? = nil) {
        self.action = action
        self.content = content
    }
}

/// Actions a user can take in response to an elicitation request.
public enum ElicitationAction: String, Codable, Sendable {
    /// User accepted and provided a response.
    case accept

    /// User declined to provide a response.
    case decline

    /// User cancelled the elicitation.
    case cancel
}

/// Errors that can occur during elicitation.
public enum ElicitationError: Error, LocalizedError {
    /// The client does not support elicitation.
    case clientDoesNotSupportElicitation

    /// No SSE connection is available to send the request.
    case noActiveSSEConnection

    /// The elicitation request timed out.
    case timeout

    /// The user declined the elicitation.
    case declined

    /// The user cancelled the elicitation.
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
