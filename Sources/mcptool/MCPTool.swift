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

    mutating func run() async throws {
        let server = MCPServer(
            name: "mcptool",
            version: "1.0.0",
            host: host,
            port: port,
            endpoint: endpoint
        )

        await server.setInstructions("This is a reference MCP server with example tools.")

        await server.registerTool(AddTool())
        await server.registerTool(EchoTool())
        await server.registerTool(MultiplyTool())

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
