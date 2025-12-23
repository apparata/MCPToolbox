import Foundation

/// A protocol for implementing MCP prompts.
///
/// Prompts are templates that generate messages based on provided arguments.
/// They allow clients to request pre-defined conversation starters or templates.
///
/// ## Example
///
/// ```swift
/// struct GreetingPrompt: MCPPromptHandler {
///     let name = "greeting"
///     let description: String? = "Generate a personalized greeting"
///     let arguments: [PromptArgument] = [
///         PromptArgument(name: "name", description: "Person to greet", required: true)
///     ]
///
///     func get(arguments: [String: String]) async throws -> GetPromptResult {
///         let name = arguments["name"] ?? "friend"
///         return GetPromptResult(
///             description: "A greeting for \(name)",
///             messages: [
///                 PromptMessage(
///                     role: .user,
///                     content: .text(TextContent(text: "Hello, \(name)!"))
///                 )
///             ]
///         )
///     }
/// }
/// ```
public protocol MCPPromptHandler: Sendable {
    /// The unique name of the prompt.
    var name: String { get }

    /// An optional description of what the prompt does.
    var description: String? { get }

    /// The arguments that this prompt accepts.
    var arguments: [PromptArgument] { get }

    /// Generates the prompt messages with the provided arguments.
    ///
    /// - Parameter arguments: The input arguments as string key-value pairs.
    /// - Returns: The prompt result containing generated messages.
    /// - Throws: An error if generation fails.
    func get(arguments: [String: String]) async throws -> GetPromptResult
}

/// A type-erased wrapper for prompt handlers.
///
/// This struct allows storing heterogeneous prompt handlers in a collection
/// while preserving their functionality.
public struct AnyMCPPromptHandler: Sendable {
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String?
    private let _arguments: @Sendable () -> [PromptArgument]
    private let _get: @Sendable ([String: String]) async throws -> GetPromptResult

    /// Creates a type-erased wrapper for a prompt handler.
    ///
    /// - Parameter handler: The prompt handler to wrap.
    public init<T: MCPPromptHandler>(_ handler: T) {
        self._name = { handler.name }
        self._description = { handler.description }
        self._arguments = { handler.arguments }
        self._get = { arguments in try await handler.get(arguments: arguments) }
    }

    /// The unique name of the prompt.
    public var name: String { _name() }

    /// An optional description.
    public var description: String? { _description() }

    /// The prompt arguments.
    public var arguments: [PromptArgument] { _arguments() }

    /// Generates the prompt messages.
    ///
    /// - Parameter arguments: The input arguments.
    /// - Returns: The prompt result.
    public func get(arguments: [String: String]) async throws -> GetPromptResult {
        try await _get(arguments)
    }

    /// The prompt definition for listing purposes.
    public var prompt: Prompt {
        Prompt(name: name, description: description, arguments: arguments.isEmpty ? nil : arguments)
    }
}

/// An actor that manages prompt registration and retrieval.
///
/// The registry maintains a collection of prompts and provides methods for
/// registering, listing, and getting prompts.
public actor PromptRegistry {
    private var prompts: [String: AnyMCPPromptHandler] = [:]

    /// Creates a new empty prompt registry.
    public init() {}

    /// Registers a prompt handler.
    ///
    /// If a prompt with the same name already exists, it will be replaced.
    ///
    /// - Parameter handler: The prompt handler to register.
    public func register(_ handler: some MCPPromptHandler) {
        prompts[handler.name] = AnyMCPPromptHandler(handler)
    }

    /// Unregisters a prompt by name.
    ///
    /// - Parameter name: The name of the prompt to unregister.
    public func unregister(name: String) {
        prompts.removeValue(forKey: name)
    }

    /// Gets a prompt handler by name.
    ///
    /// - Parameter name: The name of the prompt.
    /// - Returns: The prompt handler, or `nil` if not found.
    public func get(name: String) -> AnyMCPPromptHandler? {
        prompts[name]
    }

    /// Lists all registered prompts.
    ///
    /// - Returns: An array of prompt definitions.
    public func list() -> [Prompt] {
        prompts.values.map { $0.prompt }
    }

    /// Gets a prompt's messages with the provided arguments.
    ///
    /// - Parameters:
    ///   - name: The name of the prompt.
    ///   - arguments: The input arguments.
    /// - Returns: The prompt result.
    /// - Throws: ``PromptError/notFound(name:)`` if the prompt doesn't exist.
    public func getPrompt(name: String, arguments: [String: String]) async throws -> GetPromptResult {
        guard let handler = prompts[name] else {
            throw PromptError.notFound(name: name)
        }
        return try await handler.get(arguments: arguments)
    }
}

/// Errors that can occur during prompt operations.
public enum PromptError: Error, LocalizedError {
    /// The requested prompt was not found.
    case notFound(name: String)

    /// The provided arguments are invalid.
    case invalidArguments(String)

    public var errorDescription: String? {
        switch self {
        case .notFound(let name):
            return "Prompt not found: \(name)"
        case .invalidArguments(let message):
            return "Invalid arguments: \(message)"
        }
    }
}

/// A prompt handler that wraps a closure.
///
/// Use this for simple prompts that can be defined inline without creating a separate type.
///
/// ## Example
///
/// ```swift
/// let helloPrompt = ClosurePromptHandler(
///     name: "hello",
///     description: "Say hello",
///     arguments: []
/// ) { _ in
///     GetPromptResult(
///         messages: [PromptMessage(role: .user, content: .text(TextContent(text: "Hello!")))]
///     )
/// }
/// ```
public struct ClosurePromptHandler: MCPPromptHandler {
    /// The unique name of the prompt.
    public let name: String

    /// An optional description.
    public let description: String?

    /// The prompt arguments.
    public let arguments: [PromptArgument]

    private let handler: @Sendable ([String: String]) async throws -> GetPromptResult

    /// Creates a closure-based prompt handler.
    ///
    /// - Parameters:
    ///   - name: The unique name of the prompt.
    ///   - description: An optional description.
    ///   - arguments: The expected arguments.
    ///   - handler: The closure to execute when getting the prompt.
    public init(
        name: String,
        description: String? = nil,
        arguments: [PromptArgument] = [],
        handler: @escaping @Sendable ([String: String]) async throws -> GetPromptResult
    ) {
        self.name = name
        self.description = description
        self.arguments = arguments
        self.handler = handler
    }

    public func get(arguments: [String: String]) async throws -> GetPromptResult {
        try await handler(arguments)
    }
}

/// A prompt handler that returns static messages.
///
/// Use this for prompts that always return the same content regardless of arguments.
///
/// ## Example
///
/// ```swift
/// let welcomePrompt = StaticPromptHandler(
///     name: "welcome",
///     description: "Welcome message",
///     messages: [
///         PromptMessage(role: .user, content: .text(TextContent(text: "Welcome to the system!")))
///     ]
/// )
/// ```
public struct StaticPromptHandler: MCPPromptHandler {
    /// The unique name of the prompt.
    public let name: String

    /// An optional description.
    public let description: String?

    /// The prompt arguments (typically empty for static prompts).
    public let arguments: [PromptArgument]

    private let messages: [PromptMessage]

    /// Creates a static prompt handler.
    ///
    /// - Parameters:
    ///   - name: The unique name of the prompt.
    ///   - description: An optional description.
    ///   - arguments: The expected arguments (typically empty).
    ///   - messages: The static messages to return.
    public init(
        name: String,
        description: String? = nil,
        arguments: [PromptArgument] = [],
        messages: [PromptMessage]
    ) {
        self.name = name
        self.description = description
        self.arguments = arguments
        self.messages = messages
    }

    public func get(arguments: [String: String]) async throws -> GetPromptResult {
        GetPromptResult(description: description, messages: messages)
    }
}
