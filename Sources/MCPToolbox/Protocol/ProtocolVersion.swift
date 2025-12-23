import Foundation

public enum MCPProtocolVersion: String, Sendable, Codable {
    case v2025_11_25 = "2025-11-25"
    case v2025_03_26 = "2025-03-26"
    case v2024_11_05 = "2024-11-05"

    public static let latest: MCPProtocolVersion = .v2025_11_25
    public static let current: MCPProtocolVersion = .v2025_11_25
}
