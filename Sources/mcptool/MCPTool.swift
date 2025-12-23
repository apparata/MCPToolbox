import ArgumentParser
import Foundation
import MCPToolbox

@main
struct MCPTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mcptool",
        abstract: "A reference MCP server implementation",
        version: "1.0.0"
    )

    @Option(name: .shortAndLong, help: "The host to bind to")
    var host: String = "127.0.0.1"

    @Option(name: .shortAndLong, help: "The port to listen on")
    var port: Int = 8080

    @Option(name: .long, help: "The endpoint path")
    var endpoint: String = "/mcp"

    @Flag(name: .shortAndLong, help: "Enable verbose logging")
    var verbose: Bool = false

    @Flag(name: .long, help: "Enable debug logging (more verbose)")
    var debug: Bool = false

    @Flag(name: .long, help: "Allow connections from remote hosts (default: localhost only)")
    var allowRemote: Bool = false

    mutating func run() async throws {
        let logLevel: MCPLogLevel = debug ? .debug : (verbose ? .info : .none)
        let logger: MCPLogger? = logLevel != .none ? ConsoleLogger(minLevel: logLevel) : nil

        let server = MCPServer(
            name: "mcptool",
            version: "1.0.0",
            host: host,
            port: port,
            endpoint: endpoint,
            localhostOnly: !allowRemote,
            logger: logger
        )

        await server.setInstructions("This is a reference MCP server with example tools.")

        await server.registerTool(AddTool())
        await server.registerTool(EchoTool())
        await server.registerTool(MultiplyTool())
        await server.registerTool(ConfirmTool())

        await server.registerResource(ServerInfoResource())
        await server.registerResource(HelpResource())

        await server.registerResourceTemplate(UserProfileTemplate())
        await server.registerResourceTemplate(DocumentTemplate())

        await server.registerPrompt(GreetingPrompt())
        await server.registerPrompt(CodeReviewPrompt())

        try await server.start()

        print("Press Ctrl+C to stop the server...")

        await waitForTerminationSignal()

        print("\nShutting down...")
        try? await server.stop()
    }

    private func waitForTerminationSignal() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let sigintSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
            let sigtermSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)

            signal(SIGINT, SIG_IGN)
            signal(SIGTERM, SIG_IGN)

            sigintSource.setEventHandler {
                sigintSource.cancel()
                sigtermSource.cancel()
                continuation.resume()
            }

            sigtermSource.setEventHandler {
                sigintSource.cancel()
                sigtermSource.cancel()
                continuation.resume()
            }

            sigintSource.resume()
            sigtermSource.resume()
        }
    }
}

struct AddTool: MCPToolHandler {
    let name = "add"
    let description = "Add two numbers together"
    let inputSchema = JSONSchema.object(
        properties: [
            "a": .number(description: "First number"),
            "b": .number(description: "Second number")
        ],
        required: ["a", "b"]
    )

    func execute(arguments: [String: JSONValue]) async throws -> CallToolResult {
        guard let a = arguments["a"]?.doubleValue,
              let b = arguments["b"]?.doubleValue else {
            throw ToolError.invalidArguments("Both 'a' and 'b' must be numbers")
        }

        let result = a + b
        return .text("Result: \(result)")
    }
}

struct EchoTool: MCPToolHandler {
    let name = "echo"
    let description = "Echo back the input text"
    let inputSchema = JSONSchema.object(
        properties: [
            "text": .string(description: "The text to echo back")
        ],
        required: ["text"]
    )

    func execute(arguments: [String: JSONValue]) async throws -> CallToolResult {
        guard let text = arguments["text"]?.stringValue else {
            throw ToolError.invalidArguments("'text' must be a string")
        }

        return .text("Echo: \(text)")
    }
}

struct MultiplyTool: MCPToolHandler {
    let name = "multiply"
    let description = "Multiply two numbers together"
    let inputSchema = JSONSchema.object(
        properties: [
            "a": .number(description: "First number"),
            "b": .number(description: "Second number")
        ],
        required: ["a", "b"]
    )

    func execute(arguments: [String: JSONValue]) async throws -> CallToolResult {
        guard let a = arguments["a"]?.doubleValue,
              let b = arguments["b"]?.doubleValue else {
            throw ToolError.invalidArguments("Both 'a' and 'b' must be numbers")
        }

        let result = a * b
        return .text("Result: \(result)")
    }
}

// MARK: - Contextual Tools (with elicitation)

struct ConfirmTool: MCPContextualToolHandler {
    let name = "confirm"
    let description = "Perform an action that requires user confirmation"
    let inputSchema = JSONSchema.object(
        properties: [
            "action": .string(description: "The action to confirm"),
            "details": .string(description: "Optional details about the action")
        ],
        required: ["action"]
    )

    func execute(arguments: [String: JSONValue], context: ToolExecutionContext) async throws -> CallToolResult {
        guard let action = arguments["action"]?.stringValue, !action.isEmpty else {
            throw ToolError.invalidArguments("'action' must be a non-empty string")
        }

        let details = arguments["details"]?.stringValue ?? ""

        // Create the confirmation message
        let message = details.isEmpty
            ? "Do you want to proceed with: \(action)?"
            : "Do you want to proceed with: \(action)?\n\nDetails: \(details)"

        // Define the expected response schema
        let schema = JSONSchema.object(
            properties: [
                "confirmed": .boolean(description: "Whether the user confirmed the action"),
                "reason": .string(description: "Optional reason for the decision")
            ],
            required: ["confirmed"]
        )

        // Request user confirmation via elicitation
        do {
            let result = try await context.requestInput(message: message, schema: schema)

            switch result.action {
            case .accept:
                if let content = result.content,
                   let confirmed = content["confirmed"]?.boolValue {
                    if confirmed {
                        let reason = content["reason"]?.stringValue ?? "No reason provided"
                        return .text("Action '\(action)' confirmed by user. Reason: \(reason)")
                    } else {
                        let reason = content["reason"]?.stringValue ?? "No reason provided"
                        return .text("Action '\(action)' rejected by user. Reason: \(reason)")
                    }
                }
                return .text("Action '\(action)' accepted but no confirmation data received")

            case .decline:
                return .text("User declined to provide confirmation for '\(action)'")

            case .cancel:
                return .text("User cancelled the confirmation for '\(action)'")
            }
        } catch let error as ElicitationError {
            switch error {
            case .clientDoesNotSupportElicitation:
                return .error("This client does not support elicitation. Action '\(action)' requires user confirmation.")
            case .noActiveSSEConnection:
                return .error("No active SSE connection. User confirmation requires SSE.")
            case .timeout:
                return .error("Confirmation request timed out for '\(action)'")
            case .declined:
                return .text("User declined to confirm '\(action)'")
            case .cancelled:
                return .text("User cancelled confirmation for '\(action)'")
            }
        }
    }
}

// MARK: - Resources

struct ServerInfoResource: MCPResourceHandler {
    let uri = "info://server"
    let name = "Server Info"
    let description: String? = "Information about this MCP server"
    let mimeType: String? = "application/json"

    func read() async throws -> [ResourceContents] {
        let info = """
        {
            "name": "mcptool",
            "version": "1.0.0",
            "protocol": "2025-11-25",
            "capabilities": ["tools", "resources", "prompts"],
            "description": "A reference MCP server implementation in Swift"
        }
        """
        return [.text(TextResourceContents(uri: uri, mimeType: mimeType, text: info))]
    }
}

struct HelpResource: MCPResourceHandler {
    let uri = "help://commands"
    let name = "Available Commands"
    let description: String? = "Help documentation for available tools"
    let mimeType: String? = "text/markdown"

    func read() async throws -> [ResourceContents] {
        let help = """
        # MCPTool Help

        ## Available Tools

        ### add
        Add two numbers together.
        - **Arguments**: `a` (number), `b` (number)
        - **Example**: `{"a": 5, "b": 3}` → `8`

        ### multiply
        Multiply two numbers together.
        - **Arguments**: `a` (number), `b` (number)
        - **Example**: `{"a": 4, "b": 7}` → `28`

        ### echo
        Echo back the input text.
        - **Arguments**: `text` (string)
        - **Example**: `{"text": "Hello"}` → `"Echo: Hello"`

        ## Available Prompts

        ### greeting
        Generate a personalized greeting message.

        ### code-review
        Generate a code review prompt for the given code.
        """
        return [.text(TextResourceContents(uri: uri, mimeType: mimeType, text: help))]
    }
}

// MARK: - Prompts

struct GreetingPrompt: MCPPromptHandler {
    let name = "greeting"
    let description: String? = "Generate a personalized greeting message"
    let arguments: [PromptArgument] = [
        PromptArgument(name: "name", description: "The name of the person to greet", required: true),
        PromptArgument(name: "style", description: "Greeting style: formal, casual, or friendly", required: false)
    ]

    func get(arguments: [String: String]) async throws -> GetPromptResult {
        let name = arguments["name"] ?? "friend"
        let style = arguments["style"] ?? "friendly"

        let greeting: String
        switch style {
        case "formal":
            greeting = "Dear \(name), I hope this message finds you well."
        case "casual":
            greeting = "Hey \(name)! What's up?"
        default:
            greeting = "Hello \(name)! It's great to connect with you."
        }

        return GetPromptResult(
            description: "A \(style) greeting for \(name)",
            messages: [
                PromptMessage(
                    role: .user,
                    content: .text(TextContent(text: greeting))
                )
            ]
        )
    }
}

struct CodeReviewPrompt: MCPPromptHandler {
    let name = "code-review"
    let description: String? = "Generate a code review prompt for analyzing code"
    let arguments: [PromptArgument] = [
        PromptArgument(name: "code", description: "The code to review", required: true),
        PromptArgument(name: "language", description: "Programming language (e.g., swift, python)", required: false),
        PromptArgument(name: "focus", description: "Review focus: security, performance, style, or all", required: false)
    ]

    func get(arguments: [String: String]) async throws -> GetPromptResult {
        let code = arguments["code"] ?? ""
        let language = arguments["language"] ?? "unknown"
        let focus = arguments["focus"] ?? "all"

        let focusAreas: String
        switch focus {
        case "security":
            focusAreas = "Focus specifically on security vulnerabilities, input validation, and potential exploits."
        case "performance":
            focusAreas = "Focus on performance optimizations, algorithmic efficiency, and resource usage."
        case "style":
            focusAreas = "Focus on code style, naming conventions, and readability."
        default:
            focusAreas = "Review all aspects including correctness, security, performance, and code style."
        }

        let prompt = """
        Please review the following \(language) code:

        ```\(language)
        \(code)
        ```

        \(focusAreas)

        Provide specific, actionable feedback with line references where applicable.
        """

        return GetPromptResult(
            description: "Code review prompt for \(language) code with \(focus) focus",
            messages: [
                PromptMessage(
                    role: .user,
                    content: .text(TextContent(text: prompt))
                )
            ]
        )
    }
}

// MARK: - Resource Templates

struct UserProfileTemplate: MCPResourceTemplateHandler {
    let uriTemplate = "user://{userId}/profile"
    let name = "User Profile"
    let description: String? = "Get profile information for a user by ID"
    let mimeType: String? = "application/json"

    func matches(uri: String) -> [String: String]? {
        let handler = SimpleTemplateResourceHandler(
            uriTemplate: uriTemplate,
            name: name,
            handler: { _, _ in [] }
        )
        return handler.matches(uri: uri)
    }

    func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents] {
        let userId = parameters["userId"] ?? "unknown"

        let profile = """
        {
            "id": "\(userId)",
            "name": "User \(userId)",
            "email": "\(userId)@example.com",
            "role": "member",
            "created": "2024-01-15T10:30:00Z"
        }
        """

        return [.text(TextResourceContents(uri: uri, mimeType: mimeType, text: profile))]
    }
}

struct DocumentTemplate: MCPResourceTemplateHandler {
    let uriTemplate = "docs://{topic}"
    let name = "Documentation"
    let description: String? = "Get documentation for a specific topic"
    let mimeType: String? = "text/markdown"

    func matches(uri: String) -> [String: String]? {
        let handler = SimpleTemplateResourceHandler(
            uriTemplate: uriTemplate,
            name: name,
            handler: { _, _ in [] }
        )
        return handler.matches(uri: uri)
    }

    func read(uri: String, parameters: [String: String]) async throws -> [ResourceContents] {
        let topic = parameters["topic"] ?? "unknown"

        let docs: String
        switch topic.lowercased() {
        case "tools":
            docs = """
            # Tools Documentation

            This MCP server provides the following tools:

            ## add
            Adds two numbers together.

            ## multiply
            Multiplies two numbers together.

            ## echo
            Echoes back the input text.
            """
        case "resources":
            docs = """
            # Resources Documentation

            This MCP server provides static and dynamic resources.

            ## Static Resources
            - `info://server` - Server information
            - `help://commands` - Available commands help

            ## Resource Templates
            - `user://{userId}/profile` - User profile by ID
            - `docs://{topic}` - Documentation by topic
            """
        case "prompts":
            docs = """
            # Prompts Documentation

            This MCP server provides the following prompts:

            ## greeting
            Generate a personalized greeting message.
            - **name** (required): The name of the person to greet
            - **style** (optional): formal, casual, or friendly

            ## code-review
            Generate a code review prompt for analyzing code.
            - **code** (required): The code to review
            - **language** (optional): Programming language
            - **focus** (optional): security, performance, style, or all
            """
        default:
            docs = """
            # \(topic.capitalized)

            Documentation for "\(topic)" is not available.

            Available topics: tools, resources, prompts
            """
        }

        return [.text(TextResourceContents(uri: uri, mimeType: mimeType, text: docs))]
    }
}
