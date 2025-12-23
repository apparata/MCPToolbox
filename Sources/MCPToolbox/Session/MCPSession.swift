import Foundation
import NIOCore

public actor MCPSession {
    public let id: String
    public let createdAt: Date
    public private(set) var clientInfo: Implementation?
    public private(set) var clientCapabilities: ClientCapabilities?
    public private(set) var protocolVersion: String?
    public private(set) var isInitialized: Bool = false

    private var sseConnections: [String: SSEConnection] = [:]
    private var eventSequence: Int = 0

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
}

public struct SSEConnection: Sendable {
    public let streamId: String
    public let createdAt: Date
    public var lastEventId: String?

    public init(streamId: String, lastEventId: String? = nil) {
        self.streamId = streamId
        self.createdAt = Date()
        self.lastEventId = lastEventId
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
