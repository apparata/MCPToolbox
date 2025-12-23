import Foundation

/// Log levels for MCP server logging.
///
/// Levels are ordered from most verbose (debug) to least verbose (none).
public enum MCPLogLevel: Int, Sendable, Comparable {
    /// Debug-level messages for development.
    case debug = 0

    /// Informational messages about normal operation.
    case info = 1

    /// Warning messages for potentially problematic situations.
    case warning = 2

    /// Error messages for failures that may need attention.
    case error = 3

    /// Disable logging entirely.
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

/// A protocol for logging MCP server messages.
///
/// Implement this protocol to provide custom logging behavior.
/// The logger filters messages based on ``minLevel``.
///
/// ## Example
///
/// ```swift
/// struct MyLogger: MCPLogger {
///     let minLevel: MCPLogLevel = .info
///
///     func log(_ level: MCPLogLevel, _ message: () -> String) {
///         print("[\(level)] \(message())")
///     }
/// }
/// ```
public protocol MCPLogger: Sendable {
    /// The minimum log level to output.
    var minLevel: MCPLogLevel { get }

    /// Logs a message at the specified level.
    ///
    /// The message closure is only evaluated if the level passes the filter.
    ///
    /// - Parameters:
    ///   - level: The log level.
    ///   - message: A closure that produces the message.
    func log(_ level: MCPLogLevel, _ message: () -> String)
}

extension MCPLogger {
    /// Logs a debug message.
    ///
    /// - Parameter message: The message to log.
    public func debug(_ message: @autoclosure () -> String) {
        guard minLevel <= .debug else { return }
        log(.debug, message)
    }

    /// Logs an info message.
    ///
    /// - Parameter message: The message to log.
    public func info(_ message: @autoclosure () -> String) {
        guard minLevel <= .info else { return }
        log(.info, message)
    }

    /// Logs a warning message.
    ///
    /// - Parameter message: The message to log.
    public func warning(_ message: @autoclosure () -> String) {
        guard minLevel <= .warning else { return }
        log(.warning, message)
    }

    /// Logs an error message.
    ///
    /// - Parameter message: The message to log.
    public func error(_ message: @autoclosure () -> String) {
        guard minLevel <= .error else { return }
        log(.error, message)
    }
}

/// A logger that writes to standard error.
///
/// Messages are written to stderr with optional timestamps.
public struct ConsoleLogger: MCPLogger {
    /// The minimum log level to output.
    public let minLevel: MCPLogLevel

    /// Whether to include timestamps in output.
    public let includeTimestamp: Bool

    /// Creates a console logger.
    ///
    /// - Parameters:
    ///   - minLevel: The minimum level to log. Defaults to `.info`.
    ///   - includeTimestamp: Whether to include timestamps. Defaults to `true`.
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

/// A logger that discards all messages.
///
/// Use this when logging should be completely disabled.
public struct NullLogger: MCPLogger {
    /// Always returns `.none` to disable all logging.
    public let minLevel: MCPLogLevel = .none

    /// Creates a null logger.
    public init() {}

    public func log(_ level: MCPLogLevel, _ message: () -> String) {
        // Do nothing - message closure is never called
    }
}
