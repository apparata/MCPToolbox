import Foundation

/// Context provided to tools during execution, enabling features like elicitation
public struct ToolExecutionContext: Sendable {
    /// Function to request user input via elicitation
    public let elicit: @Sendable (String, JSONSchema) async throws -> ElicitationResult

    public init(elicit: @escaping @Sendable (String, JSONSchema) async throws -> ElicitationResult) {
        self.elicit = elicit
    }

    /// Request user input with a message and expected schema
    public func requestInput(message: String, schema: JSONSchema) async throws -> ElicitationResult {
        try await elicit(message, schema)
    }
}

public protocol MCPToolHandler: Sendable {
    var name: String { get }
    var description: String { get }
    var inputSchema: JSONSchema { get }

    func execute(arguments: [String: JSONValue]) async throws -> CallToolResult
}

/// Protocol for tools that need access to execution context (e.g., for elicitation)
public protocol MCPContextualToolHandler: Sendable {
    var name: String { get }
    var description: String { get }
    var inputSchema: JSONSchema { get }

    func execute(arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult
}

public struct AnyMCPToolHandler: Sendable {
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String
    private let _inputSchema: @Sendable () -> JSONSchema
    private let _execute: @Sendable ([String: JSONValue]) async throws -> CallToolResult
    private let _executeWithContext: @Sendable ([String: JSONValue], ToolExecutionContext) async throws -> CallToolResult
    public let needsContext: Bool

    public init<T: MCPToolHandler>(_ handler: T) {
        self._name = { handler.name }
        self._description = { handler.description }
        self._inputSchema = { handler.inputSchema }
        self._execute = { arguments in try await handler.execute(arguments: arguments) }
        self._executeWithContext = { arguments, _ in try await handler.execute(arguments: arguments) }
        self.needsContext = false
    }

    public init<T: MCPContextualToolHandler>(_ handler: T) {
        self._name = { handler.name }
        self._description = { handler.description }
        self._inputSchema = { handler.inputSchema }
        self._execute = { _ in throw ToolError.executionFailed("This tool requires execution context") }
        self._executeWithContext = { arguments, context in try await handler.execute(arguments: arguments, context: context) }
        self.needsContext = true
    }

    public var name: String { _name() }
    public var description: String { _description() }
    public var inputSchema: JSONSchema { _inputSchema() }

    public func execute(arguments: [String: JSONValue]) async throws -> CallToolResult {
        try await _execute(arguments)
    }

    public func execute(arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult {
        try await _executeWithContext(arguments, context)
    }

    public var tool: Tool {
        Tool(name: name, description: description, inputSchema: inputSchema)
    }
}

public actor ToolRegistry {
    private var tools: [String: AnyMCPToolHandler] = [:]

    public init() {}

    public func register(_ handler: some MCPToolHandler) {
        tools[handler.name] = AnyMCPToolHandler(handler)
    }

    public func register(_ handler: some MCPContextualToolHandler) {
        tools[handler.name] = AnyMCPToolHandler(handler)
    }

    public func unregister(name: String) {
        tools.removeValue(forKey: name)
    }

    public func get(name: String) -> AnyMCPToolHandler? {
        tools[name]
    }

    public func list() -> [Tool] {
        tools.values.map { $0.tool }
    }

    public func execute(name: String, arguments: [String: JSONValue]) async throws -> CallToolResult {
        guard let handler = tools[name] else {
            throw ToolError.notFound(name: name)
        }
        return try await handler.execute(arguments: arguments)
    }

    public func execute(name: String, arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult {
        guard let handler = tools[name] else {
            throw ToolError.notFound(name: name)
        }
        return try await handler.execute(arguments: arguments, context: context)
    }

    public func needsContext(name: String) -> Bool {
        tools[name]?.needsContext ?? false
    }
}

public enum ToolError: Error, LocalizedError {
    case notFound(name: String)
    case invalidArguments(String)
    case executionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notFound(let name):
            return "Tool not found: \(name)"
        case .invalidArguments(let message):
            return "Invalid arguments: \(message)"
        case .executionFailed(let message):
            return "Tool execution failed: \(message)"
        }
    }
}

public struct ClosureToolHandler: MCPToolHandler {
    public let name: String
    public let description: String
    public let inputSchema: JSONSchema
    private let handler: @Sendable ([String: JSONValue]) async throws -> CallToolResult

    public init(
        name: String,
        description: String,
        inputSchema: JSONSchema,
        handler: @escaping @Sendable ([String: JSONValue]) async throws -> CallToolResult
    ) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
        self.handler = handler
    }

    public func execute(arguments: [String: JSONValue]) async throws -> CallToolResult {
        try await handler(arguments)
    }
}
