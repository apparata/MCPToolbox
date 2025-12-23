import Foundation
import NIOCore
import NIOPosix
import NIOHTTP1

public actor StreamableHTTPTransport {
    private let host: String
    private let port: Int
    private let endpoint: String
    private let allowedOrigins: [String]?

    private var channel: Channel?
    private var eventLoopGroup: EventLoopGroup?

    public weak var delegate: MCPTransportDelegate?

    public init(
        host: String = "127.0.0.1",
        port: Int = 8080,
        endpoint: String = "/mcp",
        allowedOrigins: [String]? = nil
    ) {
        self.host = host
        self.port = port
        self.endpoint = endpoint
        self.allowedOrigins = allowedOrigins
    }

    public func start() async throws {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: System.coreCount)
        self.eventLoopGroup = group

        let delegateBox = DelegateBox(delegate: delegate)

        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(.backlog, value: 256)
            .serverChannelOption(.socketOption(.so_reuseaddr), value: 1)
            .childChannelInitializer { channel in
                channel.pipeline.configureHTTPServerPipeline().flatMap {
                    channel.pipeline.addHandler(
                        HTTPHandler(
                            endpoint: self.endpoint,
                            allowedOrigins: self.allowedOrigins,
                            delegateBox: delegateBox
                        )
                    )
                }
            }
            .childChannelOption(.socketOption(.so_reuseaddr), value: 1)
            .childChannelOption(.maxMessagesPerRead, value: 16)
            .childChannelOption(.recvAllocator, value: AdaptiveRecvByteBufferAllocator())

        let channel = try await bootstrap.bind(host: host, port: port).get()
        self.channel = channel

        print("MCP Server started on \(host):\(port)\(endpoint)")
    }

    public func stop() async throws {
        try await channel?.close()
        try await eventLoopGroup?.shutdownGracefully()
        self.channel = nil
        self.eventLoopGroup = nil
    }

    public var isRunning: Bool {
        channel != nil
    }
}

public protocol MCPTransportDelegate: AnyObject, Sendable {
    func handleRequest(_ request: AnyJSONRPCRequest, sessionId: String?) async -> AnyJSONRPCResponse?
    func handleInitialize(_ params: InitializeParams) async -> InitializeResult
    func createSession() async -> String
    func validateSession(_ sessionId: String) async -> Bool
    func removeSession(_ sessionId: String) async
}

final class DelegateBox: @unchecked Sendable {
    weak var delegate: MCPTransportDelegate?

    init(delegate: MCPTransportDelegate?) {
        self.delegate = delegate
    }
}

final class HTTPHandler: ChannelInboundHandler, RemovableChannelHandler, @unchecked Sendable {
    typealias InboundIn = HTTPServerRequestPart
    typealias OutboundOut = HTTPServerResponsePart

    private let endpoint: String
    private let allowedOrigins: [String]?
    private let delegateBox: DelegateBox

    private var requestHead: HTTPRequestHead?
    private var bodyBuffer: ByteBuffer?

    init(endpoint: String, allowedOrigins: [String]?, delegateBox: DelegateBox) {
        self.endpoint = endpoint
        self.allowedOrigins = allowedOrigins
        self.delegateBox = delegateBox
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let reqPart = unwrapInboundIn(data)

        switch reqPart {
        case .head(let head):
            self.requestHead = head
            self.bodyBuffer = context.channel.allocator.buffer(capacity: 0)

        case .body(var body):
            self.bodyBuffer?.writeBuffer(&body)

        case .end:
            guard let head = requestHead else { return }
            handleRequest(context: context, head: head, body: bodyBuffer)
            self.requestHead = nil
            self.bodyBuffer = nil
        }
    }

    private func handleRequest(context: ChannelHandlerContext, head: HTTPRequestHead, body: ByteBuffer?) {
        let uri = head.uri.split(separator: "?").first.map(String.init) ?? head.uri

        guard uri == endpoint else {
            sendResponse(context: context, status: .notFound, body: nil)
            return
        }

        if let origins = allowedOrigins, let origin = head.headers["Origin"].first {
            if !origins.contains(origin) {
                sendErrorResponse(
                    context: context,
                    status: .forbidden,
                    error: JSONRPCErrorObject(code: .invalidRequest, message: "Invalid origin")
                )
                return
            }
        }

        if let version = head.headers["MCP-Protocol-Version"].first {
            if version != MCPProtocolVersion.current.rawValue &&
               version != MCPProtocolVersion.v2025_03_26.rawValue {
                sendResponse(context: context, status: .badRequest, body: nil)
                return
            }
        }

        let sessionId = head.headers["MCP-Session-Id"].first

        switch head.method {
        case .POST:
            handlePOST(context: context, head: head, body: body, sessionId: sessionId)
        case .GET:
            handleGET(context: context, head: head, sessionId: sessionId)
        case .DELETE:
            handleDELETE(context: context, head: head, sessionId: sessionId)
        default:
            sendResponse(context: context, status: .methodNotAllowed, body: nil)
        }
    }

    private func handlePOST(
        context: ChannelHandlerContext,
        head: HTTPRequestHead,
        body: ByteBuffer?,
        sessionId: String?
    ) {
        guard let body = body, body.readableBytes > 0 else {
            sendResponse(context: context, status: .badRequest, body: nil)
            return
        }

        let data = Data(body.readableBytesView)

        let request: AnyJSONRPCRequest
        do {
            request = try JSONDecoder().decode(AnyJSONRPCRequest.self, from: data)
        } catch {
            sendErrorResponse(
                context: context,
                status: .badRequest,
                error: JSONRPCErrorObject(code: .parseError)
            )
            return
        }

        let eventLoop = context.eventLoop
        let channel = context.channel
        let delegateBox = self.delegateBox

        let promise = eventLoop.makePromise(of: Void.self)

        promise.completeWithTask {
            await self.processRequestAsync(
                channel: channel,
                eventLoop: eventLoop,
                request: request,
                sessionId: sessionId,
                delegateBox: delegateBox
            )
        }
    }

    private func processRequestAsync(
        channel: Channel,
        eventLoop: EventLoop,
        request: AnyJSONRPCRequest,
        sessionId: String?,
        delegateBox: DelegateBox
    ) async {
        guard let delegate = delegateBox.delegate else {
            await sendResponseAsync(
                channel: channel,
                eventLoop: eventLoop,
                status: .internalServerError,
                body: nil
            )
            return
        }

        if request.method == "initialize" {
            await handleInitializeAsync(
                channel: channel,
                eventLoop: eventLoop,
                request: request,
                delegate: delegate
            )
            return
        }

        if request.method == "initialized" {
            await sendResponseAsync(channel: channel, eventLoop: eventLoop, status: .accepted, body: nil)
            return
        }

        if let sessionId = sessionId {
            let valid = await delegate.validateSession(sessionId)
            if !valid {
                await sendResponseAsync(channel: channel, eventLoop: eventLoop, status: .notFound, body: nil)
                return
            }
        }

        if request.isNotification {
            await sendResponseAsync(channel: channel, eventLoop: eventLoop, status: .accepted, body: nil)
            return
        }

        guard let requestId = request.id else {
            await sendResponseAsync(channel: channel, eventLoop: eventLoop, status: .accepted, body: nil)
            return
        }

        if let response = await delegate.handleRequest(request, sessionId: sessionId) {
            await sendJSONResponseAsync(channel: channel, eventLoop: eventLoop, response: response)
        } else {
            let error = JSONRPCErrorObject(code: .methodNotFound)
            let response = AnyJSONRPCResponse(id: requestId, error: error)
            await sendJSONResponseAsync(channel: channel, eventLoop: eventLoop, response: response)
        }
    }

    private func handleInitializeAsync(
        channel: Channel,
        eventLoop: EventLoop,
        request: AnyJSONRPCRequest,
        delegate: MCPTransportDelegate
    ) async {
        guard let requestId = request.id else {
            await sendResponseAsync(channel: channel, eventLoop: eventLoop, status: .accepted, body: nil)
            return
        }

        let params: InitializeParams
        do {
            let paramsData = try JSONEncoder().encode(request.params)
            params = try JSONDecoder().decode(InitializeParams.self, from: paramsData)
        } catch {
            let errorObj = JSONRPCErrorObject(code: .invalidParams, message: "Invalid initialize params")
            let response = AnyJSONRPCResponse(id: requestId, error: errorObj)
            await sendJSONResponseAsync(channel: channel, eventLoop: eventLoop, response: response)
            return
        }

        let result = await delegate.handleInitialize(params)
        let sessionId = await delegate.createSession()

        do {
            let resultValue = try JSONDecoder().decode(
                JSONValue.self,
                from: JSONEncoder().encode(result)
            )
            let response = AnyJSONRPCResponse(id: requestId, result: resultValue)
            await sendJSONResponseAsync(channel: channel, eventLoop: eventLoop, response: response, sessionId: sessionId)
        } catch {
            let errorObj = JSONRPCErrorObject(code: .internalError, message: "Failed to encode result")
            let response = AnyJSONRPCResponse(id: requestId, error: errorObj)
            await sendJSONResponseAsync(channel: channel, eventLoop: eventLoop, response: response)
        }
    }

    private func sendResponseAsync(
        channel: Channel,
        eventLoop: EventLoop,
        status: HTTPResponseStatus,
        body: String?
    ) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            eventLoop.execute {
                var headers = HTTPHeaders()
                if let body = body {
                    headers.add(name: "Content-Type", value: "application/json")
                    headers.add(name: "Content-Length", value: "\(body.utf8.count)")
                }

                let head = HTTPResponseHead(version: .http1_1, status: status, headers: headers)
                channel.write(HTTPServerResponsePart.head(head), promise: nil)

                if let body = body {
                    var buffer = channel.allocator.buffer(capacity: body.utf8.count)
                    buffer.writeString(body)
                    channel.write(HTTPServerResponsePart.body(.byteBuffer(buffer)), promise: nil)
                }

                channel.writeAndFlush(HTTPServerResponsePart.end(nil), promise: nil)
                continuation.resume()
            }
        }
    }

    private func sendJSONResponseAsync(
        channel: Channel,
        eventLoop: EventLoop,
        response: AnyJSONRPCResponse,
        sessionId: String? = nil
    ) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            eventLoop.execute {
                do {
                    let data = try JSONEncoder().encode(response)
                    let body = String(data: data, encoding: .utf8) ?? "{}"

                    var headers = HTTPHeaders()
                    headers.add(name: "Content-Type", value: "application/json")
                    headers.add(name: "Content-Length", value: "\(body.utf8.count)")
                    if let sessionId = sessionId {
                        headers.add(name: "MCP-Session-Id", value: sessionId)
                    }

                    let head = HTTPResponseHead(version: .http1_1, status: .ok, headers: headers)
                    channel.write(HTTPServerResponsePart.head(head), promise: nil)

                    var buffer = channel.allocator.buffer(capacity: body.utf8.count)
                    buffer.writeString(body)
                    channel.write(HTTPServerResponsePart.body(.byteBuffer(buffer)), promise: nil)
                    channel.writeAndFlush(HTTPServerResponsePart.end(nil), promise: nil)
                } catch {
                    let headers = HTTPHeaders()
                    let head = HTTPResponseHead(version: .http1_1, status: .internalServerError, headers: headers)
                    channel.write(HTTPServerResponsePart.head(head), promise: nil)
                    channel.writeAndFlush(HTTPServerResponsePart.end(nil), promise: nil)
                }
                continuation.resume()
            }
        }
    }

    private func handleGET(
        context: ChannelHandlerContext,
        head: HTTPRequestHead,
        sessionId: String?
    ) {
        guard let accept = head.headers["Accept"].first, accept.contains("text/event-stream") else {
            sendResponse(context: context, status: .methodNotAllowed, body: nil)
            return
        }

        let streamId = UUID().uuidString

        var headers = HTTPHeaders()
        headers.add(name: "Content-Type", value: "text/event-stream")
        headers.add(name: "Cache-Control", value: "no-cache")
        headers.add(name: "Connection", value: "keep-alive")
        if let sessionId = sessionId {
            headers.add(name: "MCP-Session-Id", value: sessionId)
        }

        let responseHead = HTTPResponseHead(version: .http1_1, status: .ok, headers: headers)
        context.write(wrapOutboundOut(.head(responseHead)), promise: nil)

        let primingEvent = formatSSEEvent(id: "\(streamId)-event-0", data: "")
        var buffer = context.channel.allocator.buffer(capacity: primingEvent.utf8.count)
        buffer.writeString(primingEvent)
        context.write(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)
        context.flush()
    }

    private func handleDELETE(
        context: ChannelHandlerContext,
        head: HTTPRequestHead,
        sessionId: String?
    ) {
        guard let sessionId = sessionId else {
            sendResponse(context: context, status: .badRequest, body: nil)
            return
        }

        let eventLoop = context.eventLoop
        let channel = context.channel
        let delegateBox = self.delegateBox

        let promise = eventLoop.makePromise(of: Void.self)
        promise.completeWithTask {
            if let delegate = delegateBox.delegate {
                await delegate.removeSession(sessionId)
            }
            await self.sendResponseAsync(channel: channel, eventLoop: eventLoop, status: .noContent, body: nil)
        }
    }

    private func sendResponse(context: ChannelHandlerContext, status: HTTPResponseStatus, body: String?) {
        var headers = HTTPHeaders()
        if let body = body {
            headers.add(name: "Content-Type", value: "application/json")
            headers.add(name: "Content-Length", value: "\(body.utf8.count)")
        }

        let head = HTTPResponseHead(version: .http1_1, status: status, headers: headers)
        context.write(wrapOutboundOut(.head(head)), promise: nil)

        if let body = body {
            var buffer = context.channel.allocator.buffer(capacity: body.utf8.count)
            buffer.writeString(body)
            context.write(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)
        }

        context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: nil)
    }

    private func sendErrorResponse(
        context: ChannelHandlerContext,
        status: HTTPResponseStatus,
        error: JSONRPCErrorObject
    ) {
        do {
            struct ErrorResponse: Codable {
                let jsonrpc: String
                let error: JSONRPCErrorObject
            }
            let response = ErrorResponse(jsonrpc: "2.0", error: error)
            let data = try JSONEncoder().encode(response)
            let body = String(data: data, encoding: .utf8) ?? "{}"
            sendResponse(context: context, status: status, body: body)
        } catch {
            sendResponse(context: context, status: status, body: nil)
        }
    }

    private func formatSSEEvent(id: String, data: String, event: String? = nil, retry: Int? = nil) -> String {
        var result = ""
        result += "id: \(id)\n"
        if let event = event {
            result += "event: \(event)\n"
        }
        if let retry = retry {
            result += "retry: \(retry)\n"
        }
        result += "data: \(data)\n\n"
        return result
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        print("HTTP Handler error: \(error)")
        context.close(promise: nil)
    }
}
