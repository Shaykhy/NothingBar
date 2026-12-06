// Nothing ear (1) control protocol (model B181).
// Transport: RFCOMM, service UUID aeac4a03-dff5-498f-843a-34487cf133eb (channel 15 on the ear (1)).
// Frame: 55 60 01 <cmd lo> <cmd hi> <len lo> <len hi> <seq> <payload…> <crc16-modbus lo hi>
// See PROTOCOL.md for details.
import Foundation

// MARK: - Protocol constants (Nothing ear (1), model B181)

enum Cmd {
    static let batteryGet: UInt16 = 0xC007, batteryNtfy1: UInt16 = 0xE001, batteryNtfy2: UInt16 = 0x4007
    static let ancGet: UInt16 = 0xC01E, ancSet: UInt16 = 0xF00F, ancNtfy1: UInt16 = 0xE003, ancNtfy2: UInt16 = 0x401E
    static let eqGet: UInt16 = 0xC01F, eqGetAlt: UInt16 = 0xC050, eqSet: UInt16 = 0xF010
    static let eqNtfy: UInt16 = 0x401F, eqNtfyAlt: UInt16 = 0x4050
    static let latGet: UInt16 = 0xC041, latSet: UInt16 = 0xF040, latRet: UInt16 = 0x4041, latNtfy: UInt16 = 0x7040
    static let fwGet: UInt16 = 0xC042, fwRet: UInt16 = 0x4042
    static let ring: UInt16 = 0xF002
}

enum Noise: UInt8, CaseIterable { case off = 0x05, transparency = 0x07, ancHigh = 0x01, ancLow = 0x03
    var isANC: Bool { self == .ancHigh || self == .ancLow }
}

enum EQ: UInt8, CaseIterable, Identifiable {
    case balanced = 0x00, voice = 0x01, moreTreble = 0x02, moreBass = 0x03
    var id: UInt8 { rawValue }
    var title: String {
        switch self { case .balanced: "Balanced"; case .voice: "Voice"; case .moreTreble: "More Treble"; case .moreBass: "More Bass" }
    }
}

struct Battery { var level: Int; var charging: Bool }

func crc16(_ b: [UInt8]) -> UInt16 {
    var c: UInt16 = 0xFFFF
    for x in b { c ^= UInt16(x); for _ in 0..<8 { c = (c & 1) != 0 ? (c >> 1) ^ 0xA001 : c >> 1 } }
    return c
}


// MARK: - Framing
//
// Everything below is pure (no Bluetooth, no UI) so it can be unit-tested and fuzzed:
// see Tests/main.swift and scripts/test.sh. All input from the earbuds is
// untrusted: anything in Bluetooth range that pairs as "Nothing ear (1)" can send it.

enum Frame {
    /// Largest payload we accept. Real ear (1) payloads are < 64 bytes; a tight cap means a
    /// corrupt or hostile length field can't make the parser stall waiting for kilobytes.
    static let maxPayload = 255

    static func encode(cmd: UInt16, payload: [UInt8], seq: UInt8) -> [UInt8] {
        precondition(payload.count <= maxPayload)
        var f: [UInt8] = [0x55, 0x60, 0x01, UInt8(cmd & 0xff), UInt8(cmd >> 8),
                          UInt8(payload.count & 0xff), UInt8(payload.count >> 8), seq] + payload
        let c = crc16(f)
        f += [UInt8(c & 0xff), UInt8(c >> 8)]
        return f
    }
}

struct Message: Equatable { let cmd: UInt16; let payload: [UInt8] }

/// Reassembles messages from an RFCOMM byte stream. Buffer use is bounded
/// (at most one maximal frame plus one read), and it resyncs after garbage.
struct FrameParser {
    private(set) var buffer: [UInt8] = []
    static let maxBuffer = 8 + Frame.maxPayload + 2

    mutating func feed(_ bytes: [UInt8]) -> [Message] {
        buffer += bytes
        var out: [Message] = []
        while true {
            // Drop everything before the next plausible header start.
            guard let start = buffer.firstIndex(of: 0x55) else { buffer.removeAll(); break }
            if start > 0 { buffer.removeFirst(start) }
            guard buffer.count >= 8 else { break }

            // Header sanity: control word must be 0x60 0x01 (with CRC flag) or 0x00 0x01.
            let len = Int(buffer[5]) | Int(buffer[6]) << 8
            guard (buffer[1] == 0x60 || buffer[1] == 0x00), buffer[2] == 0x01, len <= Frame.maxPayload else {
                buffer.removeFirst(); continue   // not a real header: skip this 0x55 and rescan
            }
            let body = 8 + len
            guard buffer.count >= body else { break }

            // The ear (1) sends replies without a CRC even when the header flag says otherwise,
            // so only consume two trailing bytes if they really are this frame's CRC.
            var total = body
            if buffer.count >= body + 2 {
                let c = crc16(Array(buffer[0..<body]))
                if buffer[body] == UInt8(c & 0xff) && buffer[body + 1] == UInt8(c >> 8) { total = body + 2 }
            }
            out.append(Message(cmd: UInt16(buffer[3]) | UInt16(buffer[4]) << 8, payload: Array(buffer[8..<body])))
            buffer.removeFirst(total)
        }
        // Belt and braces: never hold more than one maximal frame.
        if buffer.count > Self.maxBuffer { buffer.removeFirst(buffer.count - Self.maxBuffer) }
        return out
    }

    mutating func reset() { buffer.removeAll() }
}

// MARK: - Decoding

enum EarEvent: Equatable {
    case battery(left: Battery?, right: Battery?, case: Battery?)
    case noise(Noise)
    case eq(EQ)
    case lowLatency(Bool)
    case firmware(String)
}

extension Battery: Equatable {}

/// Turns a message into a state change. Unknown commands and malformed or out-of-range
/// payloads return nil; values are clamped so a hostile device can't produce odd UI state.
func decode(_ m: Message) -> EarEvent? {
    let p = m.payload
    switch m.cmd {
    case Cmd.batteryNtfy1, Cmd.batteryNtfy2:
        guard let count = p.first, count > 0 else { return nil }
        var l: Battery?, r: Battery?, c: Battery?
        for i in 0..<min(Int(count), 3) {
            let idx = 1 + i * 2
            guard idx + 1 < p.count else { break }
            let b = Battery(level: min(Int(p[idx + 1] & 0x7f), 100), charging: p[idx + 1] & 0x80 != 0)
            switch p[idx] { case 0x02: l = b; case 0x03: r = b; case 0x04: c = b; default: break }
        }
        return (l == nil && r == nil && c == nil) ? nil : .battery(left: l, right: r, case: c)
    case Cmd.ancNtfy1, Cmd.ancNtfy2:
        guard p.count > 1, let n = Noise(rawValue: p[1]) else { return nil }
        return .noise(n)
    case Cmd.eqNtfy, Cmd.eqNtfyAlt:
        guard let b = p.first, let e = EQ(rawValue: b) else { return nil }
        return .eq(e)
    case Cmd.latRet, Cmd.latNtfy:
        guard let b = p.first, b == 0x01 || b == 0x02 || b == 0x00 else { return nil }
        return .lowLatency(b == 0x01)
    case Cmd.fwRet:
        // Printable ASCII only, short: this string is shown in the UI.
        let s = String(decoding: p.prefix(32).filter { (0x20...0x7e).contains($0) }, as: UTF8.self)
        return s.isEmpty ? nil : .firmware(s)
    default:
        return nil
    }
}

/// Makes text from the device safe for one-line log entries and the UI.
func sanitized(_ s: String, max: Int = 64) -> String {
    String(s.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(max).map(Character.init))
}
