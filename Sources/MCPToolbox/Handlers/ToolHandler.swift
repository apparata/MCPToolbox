import Foundation

/// Context provided to tools during execution, enabling features like elicitation.
///
/// The execution context is passed to contextual tools (those implementing ``MCPContextualToolHandler``)
/// and provides access to server capabilities like requesting user input via elicitation.
///
/// ## Example
///
/// ```swift
/// func execute(arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult {
///     let result = try await context.requestInput(
///         message: "Please confirm this action",
///         schema: .object(properties: ["confirmed": .boolean()])
///     )
///     // Handle the user's response...
/// }
/// ```
public struct ToolExecutionContext: Sendable {
    /// Function to request user input via elicitation.
    public let elicit: @Sendable (String, JSONSchema) async throws -> ElicitationResult

    /// Creates a new tool execution context.
    ///
    /// - Parameter elicit: The function to call when requesting user input.
    public init(elicit: @escaping @Sendable (String, JSONSchema) async throws -> ElicitationResult) {
        self.elicit = elicit
    }

    /// Requests user input with a message and expected schema.
    ///
    /// This method sends an elicitation request to the client, which should prompt the user
    /// and return their response.
    ///
    /// - Parameters:
    ///   - message: The message to display to the user.
    ///   - schema: JSON schema describing the expected response format.
    /// - Returns: The elicitation result containing the user's response.
    /// - Throws: ``ElicitationError`` if the request fails.
    public func requestInput(message: String, schema: JSONSchema) async throws -> ElicitationResult {
        try await elicit(message, schema)
    }
}

/// A protocol for implementing MCP tools.
///
/// Tools are callable functions that clients can invoke via the `tools/call` method.
/// Implement this protocol to create custom tools for your MCP server.
///
/// ## Example
///
/// ```swift
/// struct AddTool: MCPToolHandler {
///     let name = "add"
///     let description = "Add two numbers"
///     let inputSchema = JSONSchema.object(
///         properties: [
///             "a": .number(description: "First number"),
///             "b": .number(description: "Second number")
///         ],
///         required: ["a", "b"]
///     )
///
///     func execute(arguments: [String: JSONValue]) async throws -> CallToolResult {
///         guard let a = arguments["a"]?.doubleValue,
///               let b = arguments["b"]?.doubleValue else {
///             throw ToolError.invalidArguments("Both 'a' and 'b' must be numbers")
///         }
///         return .text("Result: \(a + b)")
///     }
/// }
/// ```
public protocol MCPToolHandler: Sendable {
    /// The unique name of the tool.
    var name: String { get }

    /// A human-readable description of what the tool does.
    var description: String { get }

    /// JSON schema describing the expected input arguments.
    var inputSchema: JSONSchema { get }

    /// Executes the tool with the provided arguments.
    ///
    /// - Parameter arguments: The input arguments as a dictionary of JSON values.
    /// - Returns: The result of the tool execution.
    /// - Throws: An error if execution fails.
    func execute(arguments: [String: JSONValue]) async throws -> CallToolResult
}

/// A protocol for tools that need access to execution context.
///
/// Contextual tools receive a ``ToolExecutionContext`` that provides access to features
/// like elicitation, allowing the tool to request user input during execution.
///
/// ## Example
///
/// ```swift
/// struct ConfirmTool: MCPContextualToolHandler {
///     let name = "confirm"
///     let description = "Perform an action with user confirmation"
///     let inputSchema = JSONSchema.object(
///         properties: ["action": .string(description: "The action to confirm")],
///         required: ["action"]
///     )
///
///     func execute(arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult {
///         let action = arguments["action"]?.stringValue ?? ""
///         let result = try await context.requestInput(
///             message: "Confirm: \(action)?",
///             schema: .object(properties: ["confirmed": .boolean()])
///         )
///         // Handle confirmation...
///     }
/// }
/// ```
public protocol MCPContextualToolHandler: Sendable {
    /// The unique name of the tool.
    var name: String { get }

    /// A human-readable description of what the tool does.
    var description: String { get }

    /// JSON schema describing the expected input arguments.
    var inputSchema: JSONSchema { get }

    /// Executes the tool with the provided arguments and context.
    ///
    /// - Parameters:
    ///   - arguments: The input arguments as a dictionary of JSON values.
    ///   - context: The execution context providing access to server features.
    /// - Returns: The result of the tool execution.
    /// - Throws: An error if execution fails.
    func execute(arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult
}

/// A type-erased wrapper for tool handlers.
///
/// This struct allows storing heterogeneous tool handlers in a collection
/// while preserving their functionality.
public struct AnyMCPToolHandler: Sendable {
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String
    private let _inputSchema: @Sendable () -> JSONSchema
    private let _execute: @Sendable ([String: JSONValue]) async throws -> CallToolResult
    private let _executeWithContext: @Sendable ([String: JSONValue], ToolExecutionContext) async throws -> CallToolResult

    /// Indicates whether this tool requires execution context.
    public let needsContext: Bool

    /// Creates a type-erased wrapper for a standard tool handler.
    ///
    /// - Parameter handler: The tool handler to wrap.
    public init<T: MCPToolHandler>(_ handler: T) {
        self._name = { handler.name }
        self._description = { handler.description }
        self._inputSchema = { handler.inputSchema }
        self._execute = { arguments in try await handler.execute(arguments: arguments) }
        self._executeWithContext = { arguments, _ in try await handler.execute(arguments: arguments) }
        self.needsContext = false
    }

    /// Creates a type-erased wrapper for a contextual tool handler.
    ///
    /// - Parameter handler: The contextual tool handler to wrap.
    public init<T: MCPContextualToolHandler>(_ handler: T) {
        self._name = { handler.name }
        self._description = { handler.description }
        self._inputSchema = { handler.inputSchema }
        self._execute = { _ in throw ToolError.executionFailed("This tool requires execution context") }
        self._executeWithContext = { arguments, context in try await handler.execute(arguments: arguments, context: context) }
        self.needsContext = true
    }

    /// The unique name of the tool.
    public var name: String { _name() }

    /// A human-readable description of what the tool does.
    public var description: String { _description() }

    /// JSON schema describing the expected input arguments.
    public var inputSchema: JSONSchema { _inputSchema() }

    /// Executes the tool without context.
    ///
    /// - Parameter arguments: The input arguments.
    /// - Returns: The result of the tool execution.
    /// - Throws: ``ToolError/executionFailed(_:)`` if the tool requires context.
    public func execute(arguments: [String: JSONValue]) async throws -> CallToolResult {
        try await _execute(arguments)
    }

    /// Executes the tool with context.
    ///
    /// - Parameters:
    ///   - arguments: The input arguments.
    ///   - context: The execution context.
    /// - Returns: The result of the tool execution.
    public func execute(arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult {
        try await _executeWithContext(arguments, context)
    }

    /// The tool definition for listing purposes.
    public var tool: Tool {
        Tool(name: name, description: description, inputSchema: inputSchema)
    }
}

/// An actor that manages tool registration and execution.
///
/// The registry maintains a collection of tools and provides methods for
/// registering, listing, and executing tools.
public actor ToolRegistry {
    private var tools: [String: AnyMCPToolHandler] = [:]

    /// Creates a new empty tool registry.
    public init() {}

    /// Registers a tool handler.
    ///
    /// If a tool with the same name already exists, it will be replaced.
    ///
    /// - Parameter handler: The tool handler to register.
    public func register(_ handler: some MCPToolHandler) {
        tools[handler.name] = AnyMCPToolHandler(handler)
    }

    /// Registers a contextual tool handler.
    ///
    /// If a tool with the same name already exists, it will be replaced.
    ///
    /// - Parameter handler: The contextual tool handler to register.
    public func register(_ handler: some MCPContextualToolHandler) {
        tools[handler.name] = AnyMCPToolHandler(handler)
    }

    /// Unregisters a tool by name.
    ///
    /// - Parameter name: The name of the tool to unregister.
    public func unregister(name: String) {
        tools.removeValue(forKey: name)
    }

    /// Gets a tool handler by name.
    ///
    /// - Parameter name: The name of the tool.
    /// - Returns: The tool handler, or `nil` if not found.
    public func get(name: String) -> AnyMCPToolHandler? {
        tools[name]
    }

    /// Lists all registered tools.
    ///
    /// - Returns: An array of tool definitions.
    public func list() -> [Tool] {
        tools.values.map { $0.tool }
    }

    /// Executes a tool by name without context.
    ///
    /// - Parameters:
    ///   - name: The name of the tool to execute.
    ///   - arguments: The input arguments.
    /// - Returns: The result of the tool execution.
    /// - Throws: ``ToolError/notFound(name:)`` if the tool doesn't exist.
    public func execute(name: String, arguments: [String: JSONValue]) async throws -> CallToolResult {
        guard let handler = tools[name] else {
            throw ToolError.notFound(name: name)
        }
        return try await handler.execute(arguments: arguments)
    }

    /// Executes a tool by name with context.
    ///
    /// - Parameters:
    ///   - name: The name of the tool to execute.
    ///   - arguments: The input arguments.
    ///   - context: The execution context.
    /// - Returns: The result of the tool execution.
    /// - Throws: ``ToolError/notFound(name:)`` if the tool doesn't exist.
    public func execute(name: String, arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult {
        guard let handler = tools[name] else {
            throw ToolError.notFound(name: name)
        }
        return try await handler.execute(arguments: arguments, context: context)
    }

    /// Checks if a tool requires execution context.
    ///
    /// - Parameter name: The name of the tool.
    /// - Returns: `true` if the tool requires context, `false` otherwise.
    public func needsContext(name: String) -> Bool {
        tools[name]?.needsContext ?? false
    }
}

/// Errors that can occur during tool operations.
public enum ToolError: Error, LocalizedError {
    /// The requested tool was not found.
    case notFound(name: String)

    /// The provided arguments are invalid.
    case invalidArguments(String)

    /// Tool execution failed.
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

/// A tool handler that wraps a closure.
///
/// Use this for simple tools that can be defined inline without creating a separate type.
///
/// ## Example
///
/// ```swift
/// let echoTool = ClosureToolHandler(
///     name: "echo",
///     description: "Echo back the input",
///     inputSchema: .object(properties: ["text": .string()])
/// ) { arguments in
///     let text = arguments["text"]?.stringValue ?? ""
///     return .text("Echo: \(text)")
/// }
/// ```
public struct ClosureToolHandler: MCPToolHandler {
    /// The unique name of the tool.
    public let name: String

    /// A human-readable description of what the tool does.
    public let description: String

    /// JSON schema describing the expected input arguments.
    public let inputSchema: JSONSchema

    private let handler: @Sendable ([String: JSONValue]) async throws -> CallToolResult

    /// Creates a closure-based tool handler.
    ///
    /// - Parameters:
    ///   - name: The unique name of the tool.
    ///   - description: A human-readable description.
    ///   - inputSchema: JSON schema for input arguments.
    ///   - handler: The closure to execute when the tool is called.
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
