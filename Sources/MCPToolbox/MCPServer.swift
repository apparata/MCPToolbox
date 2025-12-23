import Foundation

public actor MCPServer: MCPTransportDelegate {
    private let serverInfo: Implementation
    private let transport: StreamableHTTPTransport
    private let sessionManager: SessionManager

    private let toolRegistry: ToolRegistry
    private let resourceRegistry: ResourceRegistry
    private let resourceTemplateRegistry: ResourceTemplateRegistry
    private let promptRegistry: PromptRegistry

    private var instructions: String?
    private let logger: MCPLogger

    public init(
        name: String,
        version: String,
        host: String = "127.0.0.1",
        port: Int = 8080,
        endpoint: String = "/mcp",
        allowedOrigins: [String]? = nil,
        localhostOnly: Bool = true,
        logger: MCPLogger? = nil
    ) {
        self.serverInfo = Implementation(name: name, version: version)
        self.logger = logger ?? NullLogger()
        self.transport = StreamableHTTPTransport(
            host: host,
            port: port,
            endpoint: endpoint,
            allowedOrigins: allowedOrigins,
            localhostOnly: localhostOnly,
            logger: self.logger
        )
        self.sessionManager = SessionManager()
        self.toolRegistry = ToolRegistry()
        self.resourceRegistry = ResourceRegistry()
        self.resourceTemplateRegistry = ResourceTemplateRegistry()
        self.promptRegistry = PromptRegistry()
    }

    public func setInstructions(_ instructions: String?) {
        self.instructions = instructions
    }

    public func registerTool(_ handler: some MCPToolHandler) async {
        await toolRegistry.register(handler)
    }

    public func registerResource(_ handler: some MCPResourceHandler) async {
        await resourceRegistry.register(handler)
    }

    public func registerResourceTemplate(_ handler: some MCPResourceTemplateHandler) async {
        await resourceTemplateRegistry.register(handler)
    }

    public func registerPrompt(_ handler: some MCPPromptHandler) async {
        await promptRegistry.register(handler)
    }

    public func start() async throws {
        await transport.setDelegate(self)
        try await transport.start()
    }

    public func stop() async throws {
        try await transport.stop()
    }

    public var isRunning: Bool {
        get async {
            await transport.isRunning
        }
    }

    nonisolated public func handleRequest(
        _ request: AnyJSONRPCRequest,
        sessionId: String?
    ) async -> AnyJSONRPCResponse? {
        await handleRequestInternal(request, sessionId: sessionId)
    }

    private func handleRequestInternal(
        _ request: AnyJSONRPCRequest,
        sessionId: String?
    ) async -> AnyJSONRPCResponse? {
        guard let requestId = request.id else {
            return nil
        }

        switch request.method {
        case "ping":
            return makeResponse(id: requestId, result: EmptyResult())

        case "tools/list":
            let tools = await toolRegistry.list()
            let result = ListToolsResult(tools: tools)
            return makeResponse(id: requestId, result: result)

        case "tools/call":
            return await handleToolCall(requestId: requestId, params: request.params)

        case "resources/list":
            let resources = await resourceRegistry.list()
            let result = ListResourcesResult(resources: resources)
            return makeResponse(id: requestId, result: result)

        case "resources/read":
            return await handleResourceRead(requestId: requestId, params: request.params)

        case "resources/templates/list":
            let templates = await resourceTemplateRegistry.list()
            let result = ListResourceTemplatesResult(resourceTemplates: templates)
            return makeResponse(id: requestId, result: result)

        case "prompts/list":
            let prompts = await promptRegistry.list()
            let result = ListPromptsResult(prompts: prompts)
            return makeResponse(id: requestId, result: result)

        case "prompts/get":
            return await handlePromptGet(requestId: requestId, params: request.params)

        default:
            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .methodNotFound)
            )
        }
    }

    private func handleToolCall(requestId: RequestID, params: JSONValue?) async -> AnyJSONRPCResponse {
        guard let params = params,
              let name = params["name"]?.stringValue else {
            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .invalidParams, message: "Missing tool name")
            )
        }

        let arguments = params["arguments"]?.objectValue ?? [:]

        do {
            let result = try await toolRegistry.execute(name: name, arguments: arguments)
            return makeResponse(id: requestId, result: result)
        } catch let error as ToolError {
            let result = CallToolResult.error(error.localizedDescription)
            return makeResponse(id: requestId, result: result)
        } catch {
            let result = CallToolResult.error(error.localizedDescription)
            return makeResponse(id: requestId, result: result)
        }
    }

    private func handleResourceRead(requestId: RequestID, params: JSONValue?) async -> AnyJSONRPCResponse {
        guard let params = params,
              let uri = params["uri"]?.stringValue else {
            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .invalidParams, message: "Missing resource URI")
            )
        }

        do {
            // Try static resources first
            let contents = try await resourceRegistry.read(uri: uri)
            let result = ReadResourceResult(contents: contents)
            return makeResponse(id: requestId, result: result)
        } catch is ResourceError {
            // Fall back to resource templates
            do {
                if let contents = try await resourceTemplateRegistry.read(uri: uri) {
                    let result = ReadResourceResult(contents: contents)
                    return makeResponse(id: requestId, result: result)
                }
            } catch {
                return AnyJSONRPCResponse(
                    id: requestId,
                    error: JSONRPCErrorObject(code: .internalError, message: error.localizedDescription)
                )
            }

            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .internalError, message: "Resource not found: \(uri)")
            )
        } catch {
            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .internalError, message: error.localizedDescription)
            )
        }
    }

    private func handlePromptGet(requestId: RequestID, params: JSONValue?) async -> AnyJSONRPCResponse {
        guard let params = params,
              let name = params["name"]?.stringValue else {
            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .invalidParams, message: "Missing prompt name")
            )
        }

        var arguments: [String: String] = [:]
        if let args = params["arguments"]?.objectValue {
            for (key, value) in args {
                if let stringValue = value.stringValue {
                    arguments[key] = stringValue
                }
            }
        }

        do {
            let result = try await promptRegistry.getPrompt(name: name, arguments: arguments)
            return makeResponse(id: requestId, result: result)
        } catch {
            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .internalError, message: error.localizedDescription)
            )
        }
    }

    nonisolated public func handleInitialize(_ params: InitializeParams) async -> InitializeResult {
        await handleInitializeInternal(params)
    }

    private func handleInitializeInternal(_ params: InitializeParams) async -> InitializeResult {
        let hasTools = await !toolRegistry.list().isEmpty
        let hasResources = await !resourceRegistry.list().isEmpty
        let hasResourceTemplates = await !resourceTemplateRegistry.list().isEmpty
        let hasPrompts = await !promptRegistry.list().isEmpty

        var capabilities = ServerCapabilities()
        if hasTools {
            capabilities.tools = ToolsCapability()
        }
        if hasResources || hasResourceTemplates {
            capabilities.resources = ResourcesCapability()
        }
        if hasPrompts {
            capabilities.prompts = PromptsCapability()
        }

        return InitializeResult(
            protocolVersion: MCPProtocolVersion.current.rawValue,
            capabilities: capabilities,
            serverInfo: serverInfo,
            instructions: instructions
        )
    }

    nonisolated public func createSession() async -> String {
        let session = await sessionManager.createSession()
        return session.id
    }

    nonisolated public func validateSession(_ sessionId: String) async -> Bool {
        await sessionManager.sessionExists(id: sessionId)
    }

    nonisolated public func removeSession(_ sessionId: String) async {
        await sessionManager.removeSession(id: sessionId)
    }

    private func makeResponse<T: Codable>(id: RequestID, result: T) -> AnyJSONRPCResponse {
        do {
            let data = try JSONEncoder().encode(result)
            let value = try JSONDecoder().decode(JSONValue.self, from: data)
            return AnyJSONRPCResponse(id: id, result: value)
        } catch {
            return AnyJSONRPCResponse(
                id: id,
                error: JSONRPCErrorObject(code: .internalError, message: "Failed to encode result")
            )
        }
    }
}

extension StreamableHTTPTransport {
    func setDelegate(_ delegate: MCPTransportDelegate) {
        self.delegate = delegate
    }
}
