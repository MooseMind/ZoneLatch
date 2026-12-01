import Foundation
import os

public final class ZoneLogger {
    public static let shared = ZoneLogger()

    private let osLog = Logger(subsystem: "com.zonelatch.app", category: "ZoneLatch")
    private let queue = DispatchQueue(label: "com.zonelatch.logger", qos: .utility)
    private let maxLogBytes: UInt64 = 2 * 1024 * 1024

    public let logFileURL: URL

    private init() {
        let logsDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)
        self.logFileURL = logsDir.appendingPathComponent("ZoneLatch.log")
    }

    public func info(_ message: String) {
        write(level: "INFO", message: message)
        osLog.info("\(message, privacy: .public)")
    }

    public func warn(_ message: String) {
        write(level: "WARN", message: message)
        osLog.warning("\(message, privacy: .public)")
    }

    public func error(_ message: String) {
        write(level: "ERROR", message: message)
        osLog.error("\(message, privacy: .public)")
    }

    private func write(level: String, message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] [\(level)] \(message)\n"
        queue.async { [logFileURL, maxLogBytes] in
            if let attrs = try? FileManager.default.attributesOfItem(atPath: logFileURL.path),
               let size = attrs[.size] as? UInt64,
               size > maxLogBytes {
                let backupURL = logFileURL.deletingPathExtension().appendingPathExtension("old.log")
                try? FileManager.default.removeItem(at: backupURL)
                try? FileManager.default.moveItem(at: logFileURL, to: backupURL)
            }
            guard let data = line.data(using: .utf8) else { return }
            if FileManager.default.fileExists(atPath: logFileURL.path),
               let handle = try? FileHandle(forWritingTo: logFileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: logFileURL, options: .atomic)
            }
        }
    }
}
