import Foundation

// MARK: - Logging
//
// Writes to ~/Library/Logs/NothingBar.log. Connection events are always logged;
// raw packet dumps only when verbose logging is enabled:
//   defaults write io.github.nothingbar.NothingBar verboseLogging -bool true

let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/NothingBar.log")
let verboseLogging = UserDefaults.standard.bool(forKey: "verboseLogging")
private let maxLogBytes: UInt64 = 1_000_000
private let logFormatter = ISO8601DateFormatter()

func log(_ s: String) {
    let line = "\(logFormatter.string(from: Date())) \(s)\n"
    let fm = FileManager.default
    if let size = (try? fm.attributesOfItem(atPath: logURL.path))?[.size] as? UInt64, size > maxLogBytes {
        try? fm.removeItem(at: logURL)
    }
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
    } else {
        try? line.write(to: logURL, atomically: true, encoding: .utf8)
    }
}

func logPacket(_ s: @autoclosure () -> String) { if verboseLogging { log(s()) } }

func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }
