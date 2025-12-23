import Foundation

/// MCP protocol versions.
///
/// The protocol version is negotiated during the `initialize` handshake.
/// Servers and clients should use ``current`` for normal operation.
public enum MCPProtocolVersion: String, Sendable, Codable {
    /// Protocol version 2025-11-25.
    case v2025_11_25 = "2025-11-25"

    /// Protocol version 2025-03-26.
    case v2025_03_26 = "2025-03-26"

    /// Protocol version 2024-11-05.
    case v2024_11_05 = "2024-11-05"

    /// The latest available protocol version.
    public static let latest: MCPProtocolVersion = .v2025_11_25

    /// The current protocol version to use.
    public static let current: MCPProtocolVersion = .v2025_11_25
}
