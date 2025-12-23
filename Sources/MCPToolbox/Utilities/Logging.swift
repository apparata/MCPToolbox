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
    func log(_ level: MCPLogLevel, _ message: @autoclosure () -> String)
}

extension MCPLogger {
    public func debug(_ message: @autoclosure () -> String) {
        log(.debug, message())
    }

    public func info(_ message: @autoclosure () -> String) {
        log(.info, message())
    }

    public func warning(_ message: @autoclosure () -> String) {
        log(.warning, message())
    }

    public func error(_ message: @autoclosure () -> String) {
        log(.error, message())
    }
}

public struct ConsoleLogger: MCPLogger {
    public let minLevel: MCPLogLevel
    public let includeTimestamp: Bool

    public init(minLevel: MCPLogLevel = .info, includeTimestamp: Bool = true) {
        self.minLevel = minLevel
        self.includeTimestamp = includeTimestamp
    }

    public func log(_ level: MCPLogLevel, _ message: @autoclosure () -> String) {
        guard level >= minLevel else { return }

        let timestamp: String
        if includeTimestamp {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            timestamp = "[\(formatter.string(from: Date()))] "
        } else {
            timestamp = ""
        }

        print("\(timestamp)\(level.prefix) \(message())")
    }
}

public struct NullLogger: MCPLogger {
    public init() {}

    public func log(_ level: MCPLogLevel, _ message: @autoclosure () -> String) {
        // Do nothing
    }
}
