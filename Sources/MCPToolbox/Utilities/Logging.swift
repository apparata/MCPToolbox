import Foundation

public enum MCPLogLevel: Int, Sendable, Comparable {
    case debug = 0
    case info = 1
    case warning = 2
    case error = 3
    case none = 99

    public static func < (lhs: MCPLogLevel, rhs: MCPLogLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var prefix: String {
        switch self {
        case .debug: return "[DEBUG]"
        case .info: return "[INFO]"
        case .warning: return "[WARN]"
        case .error: return "[ERROR]"
        case .none: return ""
        }
    }
}

public protocol MCPLogger: Sendable {
    var minLevel: MCPLogLevel { get }
    func log(_ level: MCPLogLevel, _ message: () -> String)
}

extension MCPLogger {
    public func debug(_ message: @autoclosure () -> String) {
        guard minLevel <= .debug else { return }
        log(.debug, message)
    }

    public func info(_ message: @autoclosure () -> String) {
        guard minLevel <= .info else { return }
        log(.info, message)
    }

    public func warning(_ message: @autoclosure () -> String) {
        guard minLevel <= .warning else { return }
        log(.warning, message)
    }

    public func error(_ message: @autoclosure () -> String) {
        guard minLevel <= .error else { return }
        log(.error, message)
    }
}

public struct ConsoleLogger: MCPLogger {
    public let minLevel: MCPLogLevel
    public let includeTimestamp: Bool

    public init(minLevel: MCPLogLevel = .info, includeTimestamp: Bool = true) {
        self.minLevel = minLevel
        self.includeTimestamp = includeTimestamp
    }

    public func log(_ level: MCPLogLevel, _ message: () -> String) {
        guard level >= minLevel else { return }

        let timestamp: String
        if includeTimestamp {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            timestamp = "[\(formatter.string(from: Date()))] "
        } else {
            timestamp = ""
        }

        let output = "\(timestamp)\(level.prefix) \(message())\n"
        FileHandle.standardError.write(Data(output.utf8))
    }
}

public struct NullLogger: MCPLogger {
    public let minLevel: MCPLogLevel = .none

    public init() {}

    public func log(_ level: MCPLogLevel, _ message: () -> String) {
        // Do nothing - message closure is never called
    }
}
