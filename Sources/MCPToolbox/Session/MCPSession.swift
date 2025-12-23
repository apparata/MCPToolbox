import Foundation
import NIOCore
import NIOHTTP1

public actor MCPSession {
    public let id: String
    public let createdAt: Date
    public private(set) var clientInfo: Implementation?
    public private(set) var clientCapabilities: ClientCapabilities?
    public private(set) var protocolVersion: String?
    public private(set) var isInitialized: Bool = false

    private var sseConnections: [String: SSEConnection] = [:]
    private var eventSequence: Int = 0
    private var requestSequence: Int = 0
    private var pendingElicitations: [String: CheckedContinuation<ElicitationResult, Error>] = [:]

    public init(id: String = UUID().uuidString) {
        self.id = id
        self.createdAt = Date()
    }

    public func initialize(
        clientInfo: Implementation,
        capabilities: ClientCapabilities,
        protocolVersion: String
    ) {
        self.clientInfo = clientInfo
        self.clientCapabilities = capabilities
        self.protocolVersion = protocolVersion
        self.isInitialized = true
    }

    public func markInitialized() {
        self.isInitialized = true
    }

    public func addSSEConnection(streamId: String, connection: SSEConnection) {
        sseConnections[streamId] = connection
    }

    public func removeSSEConnection(streamId: String) {
        sseConnections.removeValue(forKey: streamId)
    }

    public func getSSEConnection(streamId: String) -> SSEConnection? {
        sseConnections[streamId]
    }

    public func nextEventId(streamId: String) -> String {
        eventSequence += 1
        return "\(streamId)-event-\(eventSequence)"
    }

    public func hasActiveConnections() -> Bool {
        !sseConnections.isEmpty
    }

    public func getFirstActiveConnection() -> SSEConnection? {
        sseConnections.values.first
    }

    public func supportsElicitation() -> Bool {
        clientCapabilities?.elicitation != nil
    }

    public func nextRequestId() -> String {
        requestSequence += 1
        return "server-\(requestSequence)"
    }

    public func registerPendingElicitation(
        requestId: String,
        continuation: CheckedContinuation<ElicitationResult, Error>
    ) {
        pendingElicitations[requestId] = continuation
    }

    public func completePendingElicitation(requestId: String, result: ElicitationResult) -> Bool {
        guard let continuation = pendingElicitations.removeValue(forKey: requestId) else {
            return false
        }
        continuation.resume(returning: result)
        return true
    }

    public func failPendingElicitation(requestId: String, error: Error) -> Bool {
        guard let continuation = pendingElicitations.removeValue(forKey: requestId) else {
            return false
        }
        continuation.resume(throwing: error)
        return true
    }

    public func cancelAllPendingElicitations() {
        for (_, continuation) in pendingElicitations {
            continuation.resume(throwing: ElicitationError.cancelled)
        }
        pendingElicitations.removeAll()
    }
}

public final class SSEConnection: @unchecked Sendable {
    public let streamId: String
    public let createdAt: Date
    public var lastEventId: String?
    public let channel: Channel
    public let eventLoop: EventLoop

    public init(streamId: String, channel: Channel, lastEventId: String? = nil) {
        self.streamId = streamId
        self.createdAt = Date()
        self.lastEventId = lastEventId
        self.channel = channel
        self.eventLoop = channel.eventLoop
    }

    public func writeSSEEvent(id: String, data: String, event: String? = nil) {
        var eventString = "id: \(id)\n"
        if let event = event {
            eventString += "event: \(event)\n"
        }
        eventString += "data: \(data)\n\n"

        let finalEventString = eventString
        eventLoop.execute {
            var buffer = self.channel.allocator.buffer(capacity: finalEventString.utf8.count)
            buffer.writeString(finalEventString)
            // Write as HTTP body part since we're in an HTTP pipeline
            let bodyPart = HTTPServerResponsePart.body(.byteBuffer(buffer))
            self.channel.writeAndFlush(bodyPart, promise: nil)
        }
    }
}

public actor SessionManager {
    private var sessions: [String: MCPSession] = [:]
    private let sessionTimeout: TimeInterval

    public init(sessionTimeout: TimeInterval = 3600) {
        self.sessionTimeout = sessionTimeout
    }

    public func createSession() -> MCPSession {
        let session = MCPSession()
        sessions[session.id] = session
        return session
    }

    public func createSession(
        clientInfo: Implementation,
        clientCapabilities: ClientCapabilities,
        protocolVersion: String
    ) async -> MCPSession {
        let session = MCPSession()
        sessions[session.id] = session
        await session.initialize(
            clientInfo: clientInfo,
            capabilities: clientCapabilities,
            protocolVersion: protocolVersion
        )
        return session
    }

    public func getSession(id: String) -> MCPSession? {
        sessions[id]
    }

    public func removeSession(id: String) {
        sessions.removeValue(forKey: id)
    }

    public func sessionExists(id: String) -> Bool {
        sessions[id] != nil
    }

    public func cleanupExpiredSessions() {
        let now = Date()
        let expiredIds = sessions.compactMap { id, session -> String? in
            let age = now.timeIntervalSince(session.createdAt)
            return age > sessionTimeout ? id : nil
        }
        for id in expiredIds {
            sessions.removeValue(forKey: id)
        }
    }

    public var activeSessions: Int {
        sessions.count
    }
}
