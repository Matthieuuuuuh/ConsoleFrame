import Foundation
import os

/// Journal minimal : os.Logger + tampon circulaire en mémoire, repris dans le diagnostic.
enum Log {
    private static let logger = Logger(subsystem: "local.consoleframe.ConsoleFrame", category: "app")
    private static let lock = NSLock()
    private static var buffer: [String] = []
    private static let capacity = 80
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        append("INFO  " + message)
    }

    static func warn(_ message: String) {
        logger.warning("\(message, privacy: .public)")
        append("WARN  " + message)
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        append("ERROR " + message)
    }

    static func recent() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }

    private static func append(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(formatter.string(from: Date()) + " " + line)
        if buffer.count > capacity {
            buffer.removeFirst(buffer.count - capacity)
        }
    }
}
