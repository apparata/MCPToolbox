import Foundation

public protocol MCPPromptHandler: Sendable {
    var name: String { get }
    var description: String? { get }
    var arguments: [PromptArgument] { get }

    func get(arguments: [String: String]) async throws -> GetPromptResult
}

public struct AnyMCPPromptHandler: Sendable {
    private let _name: @Sendable () -> String
    private let _description: @Sendable () -> String?
    private let _arguments: @Sendable () -> [PromptArgument]
    private let _get: @Sendable ([String: String]) async throws -> GetPromptResult

    public init<T: MCPPromptHandler>(_ handler: T) {
        self._name = { handler.name }
        self._description = { handler.description }
        self._arguments = { handler.arguments }
        self._get = { arguments in try await handler.get(arguments: arguments) }
    }

    public var name: String { _name() }
    public var description: String? { _description() }
    public var arguments: [PromptArgument] { _arguments() }

    public func get(arguments: [String: String]) async throws -> GetPromptResult {
        try await _get(arguments)
    }

    public var prompt: Prompt {
        Prompt(name: name, description: description, arguments: arguments.isEmpty ? nil : arguments)
    }
}

public actor PromptRegistry {
    private var prompts: [String: AnyMCPPromptHandler] = [:]

    public init() {}

    public func register(_ handler: some MCPPromptHandler) {
        prompts[handler.name] = AnyMCPPromptHandler(handler)
    }

    public func unregister(name: String) {
        prompts.removeValue(forKey: name)
    }

    public func get(name: String) -> AnyMCPPromptHandler? {
        prompts[name]
    }

    public func list() -> [Prompt] {
        prompts.values.map { $0.prompt }
    }

    public func getPrompt(name: String, arguments: [String: String]) async throws -> GetPromptResult {
        guard let handler = prompts[name] else {
            throw PromptError.notFound(name: name)
        }
        return try await handler.get(arguments: arguments)
    }
}

public enum PromptError: Error, LocalizedError {
    case notFound(name: String)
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

public struct ClosurePromptHandler: MCPPromptHandler {
    public let name: String
    public let description: String?
    public let arguments: [PromptArgument]
    private let handler: @Sendable ([String: String]) async throws -> GetPromptResult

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

public struct StaticPromptHandler: MCPPromptHandler {
    public let name: String
    public let description: String?
    public let arguments: [PromptArgument]
    private let messages: [PromptMessage]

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
