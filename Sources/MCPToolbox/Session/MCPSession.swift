import Foundation
import NIOCore
import NIOHTTP1

/// An actor representing an MCP client session.
///
/// Each connected client gets its own session that tracks initialization state,
/// client capabilities, and active SSE connections. Sessions are also responsible
/// for managing pending elicitation requests.
///
/// ## Session Lifecycle
///
/// 1. Session is created when a client first connects
/// 2. Client sends `initialize` request with its capabilities
/// 3. Server responds and session is marked as initialized
/// 4. Session tracks SSE connections and handles elicitation
/// 5. Session is removed when the client disconnects or it expires
public actor MCPSession {
    /// The unique identifier for this session.
    public let id: String

    /// The timestamp when this session was created.
    public let createdAt: Date

    /// Information about the connected client, if initialized.
    public private(set) var clientInfo: Implementation?

    /// The capabilities declared by the client during initialization.
    public private(set) var clientCapabilities: ClientCapabilities?

    /// The protocol version negotiated with the client.
    public private(set) var protocolVersion: String?

    /// Whether the client has completed the initialization handshake.
    public private(set) var isInitialized: Bool = false

    private var sseConnections: [String: SSEConnection] = [:]
    private var eventSequence: Int = 0
    private var requestSequence: Int = 0
    private var pendingElicitations: [String: CheckedContinuation<ElicitationResult, Error>] = [:]

    /// Creates a new session.
    ///
    /// - Parameter id: The session identifier. Defaults to a new UUID.
    public init(id: String = UUID().uuidString) {
        self.id = id
        self.createdAt = Date()
    }

    /// Initializes the session with client information.
    ///
    /// Called after receiving the `initialize` request from the client.
    ///
    /// - Parameters:
    ///   - clientInfo: Information about the client implementation.
    ///   - capabilities: The client's declared capabilities.
    ///   - protocolVersion: The negotiated protocol version.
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

    /// Marks the session as initialized.
    ///
    /// Called when the `initialized` notification is received from the client.
    public func markInitialized() {
        self.isInitialized = true
    }

    /// Adds an SSE connection to this session.
    ///
    /// - Parameters:
    ///   - streamId: The unique identifier for the SSE stream.
    ///   - connection: The SSE connection object.
    public func addSSEConnection(streamId: String, connection: SSEConnection) {
        sseConnections[streamId] = connection
    }

    /// Removes an SSE connection from this session.
    ///
    /// - Parameter streamId: The identifier of the stream to remove.
    public func removeSSEConnection(streamId: String) {
        sseConnections.removeValue(forKey: streamId)
    }

    /// Gets an SSE connection by stream ID.
    ///
    /// - Parameter streamId: The stream identifier.
    /// - Returns: The connection, or `nil` if not found.
    public func getSSEConnection(streamId: String) -> SSEConnection? {
        sseConnections[streamId]
    }

    /// Generates the next event ID for SSE messages.
    ///
    /// - Parameter streamId: The stream identifier to include in the event ID.
    /// - Returns: A unique event ID.
    public func nextEventId(streamId: String) -> String {
        eventSequence += 1
        return "\(streamId)-event-\(eventSequence)"
    }

    /// Checks if this session has any active SSE connections.
    ///
    /// - Returns: `true` if at least one SSE connection is active.
    public func hasActiveConnections() -> Bool {
        !sseConnections.isEmpty
    }

    /// Gets the first active SSE connection, if any.
    ///
    /// - Returns: An active SSE connection, or `nil` if none exist.
    public func getFirstActiveConnection() -> SSEConnection? {
        sseConnections.values.first
    }

    /// Checks if the client supports elicitation.
    ///
    /// - Returns: `true` if the client declared elicitation capability.
    public func supportsElicitation() -> Bool {
        clientCapabilities?.elicitation != nil
    }

    /// Generates the next request ID for server-initiated requests.
    ///
    /// - Returns: A unique request ID.
    public func nextRequestId() -> String {
        requestSequence += 1
        return "server-\(requestSequence)"
    }

    /// Registers a pending elicitation request.
    ///
    /// The continuation will be resumed when the client responds.
    ///
    /// - Parameters:
    ///   - requestId: The request ID to track.
    ///   - continuation: The continuation to resume with the result.
    public func registerPendingElicitation(
        requestId: String,
        continuation: CheckedContinuation<ElicitationResult, Error>
    ) {
        pendingElicitations[requestId] = continuation
    }

    /// Completes a pending elicitation with a result.
    ///
    /// - Parameters:
    ///   - requestId: The request ID to complete.
    ///   - result: The elicitation result from the client.
    /// - Returns: `true` if the elicitation was found and completed.
    public func completePendingElicitation(requestId: String, result: ElicitationResult) -> Bool {
        guard let continuation = pendingElicitations.removeValue(forKey: requestId) else {
            return false
        }
        continuation.resume(returning: result)
        return true
    }

    /// Fails a pending elicitation with an error.
    ///
    /// - Parameters:
    ///   - requestId: The request ID to fail.
    ///   - error: The error to throw.
    /// - Returns: `true` if the elicitation was found and failed.
    public func failPendingElicitation(requestId: String, error: Error) -> Bool {
        guard let continuation = pendingElicitations.removeValue(forKey: requestId) else {
            return false
        }
        continuation.resume(throwing: error)
        return true
    }

    /// Cancels all pending elicitation requests.
    ///
    /// All waiting continuations are resumed with a cancellation error.
    public func cancelAllPendingElicitations() {
        for (_, continuation) in pendingElicitations {
            continuation.resume(throwing: ElicitationError.cancelled)
        }
        pendingElicitations.removeAll()
    }
}

/// A Server-Sent Events connection for server-to-client communication.
///
/// SSE connections allow the server to push messages to the client without
/// the client having to poll. They are used for notifications and elicitation
/// requests.
public final class SSEConnection: @unchecked Sendable {
    /// The unique identifier for this SSE stream.
    public let streamId: String

    /// The timestamp when this connection was created.
    public let createdAt: Date

    /// The last event ID received, for resumption support.
    public var lastEventId: String?

    /// The NIO channel for writing SSE events.
    public let channel: Channel

    /// The event loop associated with this connection.
    public let eventLoop: EventLoop

    /// Creates a new SSE connection.
    ///
    /// - Parameters:
    ///   - streamId: The unique stream identifier.
    ///   - channel: The NIO channel to write to.
    ///   - lastEventId: Optional last event ID for resumption.
    public init(streamId: String, channel: Channel, lastEventId: String? = nil) {
        self.streamId = streamId
        self.createdAt = Date()
        self.lastEventId = lastEventId
        self.channel = channel
        self.eventLoop = channel.eventLoop
    }

    /// Writes an SSE event to the client.
    ///
    /// The event is formatted according to the SSE specification with
    /// `id`, optional `event`, and `data` fields.
    ///
    /// - Parameters:
    ///   - id: The event ID for resumption support.
    ///   - data: The event data (typically JSON).
    ///   - event: Optional event type name.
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

/// An actor that manages MCP sessions.
///
/// The session manager creates, retrieves, and removes sessions. It also
/// handles session expiration cleanup.
public actor SessionManager {
    private var sessions: [String: MCPSession] = [:]
    private let sessionTimeout: TimeInterval

    /// Creates a new session manager.
    ///
    /// - Parameter sessionTimeout: The timeout in seconds after which sessions expire.
    ///   Defaults to 3600 seconds (1 hour).
    public init(sessionTimeout: TimeInterval = 3600) {
        self.sessionTimeout = sessionTimeout
    }

    /// Creates a new uninitialized session.
    ///
    /// - Returns: The newly created session.
    public func createSession() -> MCPSession {
        let session = MCPSession()
        sessions[session.id] = session
        return session
    }

    /// Creates a new session with client information.
    ///
    /// This is typically called during the `initialize` request handling.
    ///
    /// - Parameters:
    ///   - clientInfo: Information about the client.
    ///   - clientCapabilities: The client's capabilities.
    ///   - protocolVersion: The negotiated protocol version.
    /// - Returns: The newly created and initialized session.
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

    /// Gets a session by its ID.
    ///
    /// - Parameter id: The session identifier.
    /// - Returns: The session, or `nil` if not found.
    public func getSession(id: String) -> MCPSession? {
        sessions[id]
    }

    /// Removes a session.
    ///
    /// - Parameter id: The session identifier to remove.
    public func removeSession(id: String) {
        sessions.removeValue(forKey: id)
    }

    /// Checks if a session exists.
    ///
    /// - Parameter id: The session identifier.
    /// - Returns: `true` if the session exists.
    public func sessionExists(id: String) -> Bool {
        sessions[id] != nil
    }

    /// Removes expired sessions.
    ///
    /// Sessions older than the configured timeout are removed.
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

    /// The number of active sessions.
    public var activeSessions: Int {
        sessions.count
    }
}
