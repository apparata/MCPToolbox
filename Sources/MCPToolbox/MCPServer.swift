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

    public func registerTool(_ handler: some MCPContextualToolHandler) async {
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

    nonisolated public func handleResponse(
        _ response: AnyJSONRPCResponse,
        sessionId: String?
    ) async -> Bool {
        await handleResponseInternal(response, sessionId: sessionId)
    }

    private func handleResponseInternal(
        _ response: AnyJSONRPCResponse,
        sessionId: String?
    ) async -> Bool {
        guard let sessionId = sessionId,
              let session = await sessionManager.getSession(id: sessionId) else {
            return false
        }

        // Extract request ID as string
        let requestId: String
        switch response.id {
        case .string(let s):
            requestId = s
        case .int(let i):
            requestId = String(i)
        case .null:
            return false
        }

        // Check for error response
        if response.error != nil {
            return await session.failPendingElicitation(requestId: requestId, error: ElicitationError.cancelled)
        }

        // Parse the result as ElicitationResult
        guard let resultValue = response.result else {
            return false
        }

        do {
            let resultData = try JSONEncoder().encode(resultValue)
            let elicitationResult = try JSONDecoder().decode(ElicitationResult.self, from: resultData)
            return await session.completePendingElicitation(requestId: requestId, result: elicitationResult)
        } catch {
            logger.error("Failed to decode elicitation result: \(error)")
            return false
        }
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
            return await handleToolCall(requestId: requestId, params: request.params, sessionId: sessionId)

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

    private func handleToolCall(requestId: RequestID, params: JSONValue?, sessionId: String?) async -> AnyJSONRPCResponse {
        guard let params = params,
              let name = params["name"]?.stringValue else {
            return AnyJSONRPCResponse(
                id: requestId,
                error: JSONRPCErrorObject(code: .invalidParams, message: "Missing tool name")
            )
        }

        let arguments = params["arguments"]?.objectValue ?? [:]

        // Create execution context with elicitation capability
        let context = ToolExecutionContext { [self] message, schema in
            guard let sessionId = sessionId else {
                throw ElicitationError.noActiveSSEConnection
            }
            return try await self.elicit(sessionId: sessionId, message: message, schema: schema)
        }

        do {
            let result = try await toolRegistry.execute(name: name, arguments: arguments, context: context)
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

    nonisolated public func createSession(params: InitializeParams) async -> String {
        let session = await sessionManager.createSession(
            clientInfo: params.clientInfo,
            clientCapabilities: params.capabilities,
            protocolVersion: params.protocolVersion
        )
        return session.id
    }

    nonisolated public func validateSession(_ sessionId: String) async -> Bool {
        await sessionManager.sessionExists(id: sessionId)
    }

    nonisolated public func removeSession(_ sessionId: String) async {
        await sessionManager.removeSession(id: sessionId)
    }

    nonisolated public func registerSSEConnection(sessionId: String, connection: SSEConnection) async {
        await registerSSEConnectionInternal(sessionId: sessionId, connection: connection)
    }

    private func registerSSEConnectionInternal(sessionId: String, connection: SSEConnection) async {
        if let session = await sessionManager.getSession(id: sessionId) {
            await session.addSSEConnection(streamId: connection.streamId, connection: connection)
            logger.debug("SSE connection registered for session \(sessionId)")
        }
    }

    nonisolated public func removeSSEConnection(sessionId: String, streamId: String) async {
        await removeSSEConnectionInternal(sessionId: sessionId, streamId: streamId)
    }

    private func removeSSEConnectionInternal(sessionId: String, streamId: String) async {
        if let session = await sessionManager.getSession(id: sessionId) {
            await session.removeSSEConnection(streamId: streamId)
            logger.debug("SSE connection removed for session \(sessionId)")
        }
    }

    // MARK: - Elicitation

    /// Request user input from the client via elicitation
    /// - Parameters:
    ///   - sessionId: The session ID to send the elicitation request to
    ///   - message: The message to display to the user
    ///   - schema: JSON schema describing the expected response format
    /// - Returns: The elicitation result containing user's response
    /// - Throws: ElicitationError if the client doesn't support elicitation or no SSE connection
    public func elicit(
        sessionId: String,
        message: String,
        schema: JSONSchema
    ) async throws -> ElicitationResult {
        guard let session = await sessionManager.getSession(id: sessionId) else {
            logger.debug("Elicitation failed: session not found for id \(sessionId)")
            throw ElicitationError.noActiveSSEConnection
        }

        let supportsElicitation = await session.supportsElicitation()
        logger.debug("Session \(sessionId) elicitation support: \(supportsElicitation)")

        guard supportsElicitation else {
            throw ElicitationError.clientDoesNotSupportElicitation
        }

        guard let connection = await session.getFirstActiveConnection() else {
            logger.debug("Elicitation failed: no active SSE connection for session \(sessionId)")
            throw ElicitationError.noActiveSSEConnection
        }

        let requestId = await session.nextRequestId()
        let eventId = await session.nextEventId(streamId: connection.streamId)

        // Create JSON-RPC request
        let params = ElicitationCreateParams(message: message, requestedSchema: schema)
        let paramsData = try JSONEncoder().encode(params)
        let paramsValue = try JSONDecoder().decode(JSONValue.self, from: paramsData)

        let request = AnyJSONRPCRequest(
            id: .string(requestId),
            method: "elicitation/create",
            params: paramsValue
        )
        let requestData = try JSONEncoder().encode(request)
        let requestJson = String(data: requestData, encoding: .utf8) ?? "{}"

        // Send via SSE
        connection.writeSSEEvent(id: eventId, data: requestJson, event: "message")

        // Wait for response with continuation
        return try await withCheckedThrowingContinuation { continuation in
            Task {
                await session.registerPendingElicitation(requestId: requestId, continuation: continuation)
            }
        }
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
