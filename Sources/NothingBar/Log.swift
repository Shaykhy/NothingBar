import Foundation
import os

// MARK: - Logging
//
// NothingBar is sandboxed, so the log lives in its container:
//   ~/Library/Containers/io.github.nothingbar.NothingBar/Data/Library/Logs/NothingBar.log
// Connection events are always logged; raw packets only with verbose logging (see README).
// The file is private to you (0600) and capped at 1 MB. Entries also go to the unified
// system log (subsystem io.github.nothingbar.NothingBar), viewable in Console.app.

let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/NothingBar.log")
let verboseLogging = UserDefaults.standard.bool(forKey: "verboseLogging")
private let maxLogBytes: UInt64 = 1_000_000
private let logFormatter = ISO8601DateFormatter()
private let systemLog = Logger(subsystem: "io.github.nothingbar.NothingBar", category: "app")

func log(_ s: String) {
    systemLog.log("\(s, privacy: .public)")   // also visible in Console.app
    let line = "\(logFormatter.string(from: Date())) \(s)\n"
    let fm = FileManager.default
    if let size = (try? fm.attributesOfItem(atPath: logURL.path))?[.size] as? UInt64, size > maxLogBytes {
        try? fm.removeItem(at: logURL)
    }
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
    } else {
        try? fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        fm.createFile(atPath: logURL.path, contents: Data(line.utf8), attributes: [.posixPermissions: 0o600])
    }
}

func logPacket(_ s: @autoclosure () -> String) { if verboseLogging { log(s()) } }

func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }
