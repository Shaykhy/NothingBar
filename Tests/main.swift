// Unit tests and a fuzzer for the protocol layer (framing + decoding).
// Run: scripts/test.sh            (unit tests + 200k fuzz iterations)
//      scripts/test.sh 5000000    (longer fuzz run)
import Foundation

var failures = 0
func check(_ cond: @autoclosure () -> Bool, _ msg: String, line: Int = #line) {
    if !cond() { failures += 1; print("FAIL (line \(line)): \(msg)") }
}
func bytes(_ s: String) -> [UInt8] {
    let h = s.replacingOccurrences(of: " ", with: "")
    return stride(from: 0, to: h.count, by: 2).map {
        UInt8(h[h.index(h.startIndex, offsetBy: $0)..<h.index(h.startIndex, offsetBy: $0 + 2)], radix: 16)!
    }
}

// MARK: Unit tests (captures from a real Nothing ear (1), firmware 0.6700.1.88)

// Encoder produces the exact frames the earbuds accept.
check(Frame.encode(cmd: 0xC007, payload: [], seq: 1) == bytes("55 60 01 07 c0 00 00 01 ac df"), "battery request")
check(Frame.encode(cmd: 0xC042, payload: [], seq: 6) == bytes("55 60 01 42 c0 00 00 06 20 d2"), "firmware request")
check(Frame.encode(cmd: 0xF00F, payload: [0x01, 0x05, 0x00], seq: 0xcd) == bytes("55 60 01 0f f0 03 00 cd 01 05 00 c4 47"), "anc off")

// Real reply stream (no CRCs), back to back in one read, as the earbuds send it.
let stream = bytes("""
55 60 01 07 40 05 00 01 02 02 5a 03 5a
55 60 01 1e 40 03 00 02 01 05 00
55 60 01 1f 40 01 00 03 00
55 60 01 41 40 01 00 05 01
55 60 01 42 40 0b 00 06 30 2e 36 37 30 30 2e 31 2e 38 38
55 00 01 01 e0 05 00 00 02 02 5a 03 5a
""".replacingOccurrences(of: "\n", with: " "))
var p = FrameParser()
let events = p.feed(stream).compactMap(decode)
check(events == [
    .battery(left: Battery(level: 90, charging: false), right: Battery(level: 90, charging: false), case: nil),
    .noise(.off), .eq(.balanced), .lowLatency(true), .firmware("0.6700.1.88"),
    .battery(left: Battery(level: 90, charging: false), right: Battery(level: 90, charging: false), case: nil),
], "decode real stream: \(events)")
check(p.buffer.isEmpty, "buffer drained")

// Same stream fed one byte at a time.
p = FrameParser()
check(stream.flatMap { p.feed([$0]) }.compactMap(decode) == events, "byte-at-a-time")

// Frames that do carry a valid CRC are consumed whole.
p = FrameParser()
let withCRC = Frame.encode(cmd: 0x401E, payload: [0x01, 0x07, 0x00], seq: 9) + Frame.encode(cmd: 0x401F, payload: [0x03], seq: 10)
check(p.feed(withCRC).compactMap(decode) == [.noise(.transparency), .eq(.moreBass)], "frames with CRC")

// Hostile values are clamped or rejected.
check(decode(Message(cmd: 0x4007, payload: [1, 0x02, 0x7f])) == .battery(left: Battery(level: 100, charging: false), right: nil, case: nil), "battery clamped to 100")
check(decode(Message(cmd: 0x4007, payload: [255])) == nil, "battery count without entries")
check(decode(Message(cmd: 0x401E, payload: [0x01, 0x99, 0x00])) == nil, "unknown ANC mode rejected")
check(decode(Message(cmd: 0x401F, payload: [0x09])) == nil, "unknown EQ rejected")
check(decode(Message(cmd: 0x4042, payload: Array("1.0\n\u{1b}[31mX".utf8))) == .firmware("1.0[31mX"), "control chars stripped from firmware")
check(decode(Message(cmd: 0x4042, payload: [UInt8](repeating: 0x41, count: 255))) == .firmware(String(repeating: "A", count: 32)), "firmware length capped")
check(sanitized("Nothing ear (1)\nFAKE LOG LINE") == "Nothing ear (1)FAKE LOG LINE", "newlines stripped from names")

// A bogus huge length field must not stall the parser: the next real frame still decodes.
p = FrameParser()
check(p.feed(bytes("55 60 01 07 40 ff ff 00") + bytes("55 60 01 1f 40 01 00 03 02")).compactMap(decode) == [.eq(.moreTreble)], "resync after oversized length")

print("unit tests: \(failures == 0 ? "passed" : "\(failures) failed")")

// MARK: Fuzzing

var rng = SystemRandomNumberGenerator()
let iterations = CommandLine.arguments.count > 1 ? Int(CommandLine.arguments[1])! : 200_000
let seeds: [[UInt8]] = stream.split(separator: 0x55, omittingEmptySubsequences: true).map { [0x55] + $0 }

func mutate(_ input: [UInt8]) -> [UInt8] {
    var b = input
    for _ in 0..<Int.random(in: 1...8, using: &rng) {
        switch Int.random(in: 0..<6, using: &rng) {
        case 0 where !b.isEmpty: b[Int.random(in: 0..<b.count, using: &rng)] = .random(in: 0...255, using: &rng)
        case 1: b.insert(.random(in: 0...255, using: &rng), at: Int.random(in: 0...b.count, using: &rng))
        case 2 where !b.isEmpty: b.remove(at: Int.random(in: 0..<b.count, using: &rng))
        case 3 where b.count > 6: b[5] = .random(in: 0...255, using: &rng); b[6] = .random(in: 0...255, using: &rng)
        case 4: b += seeds.randomElement(using: &rng)!
        default: b += (0..<Int.random(in: 0...40, using: &rng)).map { _ in .random(in: 0...255, using: &rng) }
        }
    }
    return b
}

var parsed = 0, decoded = 0, maxSeen = 0
var fp = FrameParser()
let t0 = Date()
for i in 0..<iterations {
    let input = i % 3 == 0
        ? (0..<Int.random(in: 0...300, using: &rng)).map { _ in UInt8.random(in: 0...255, using: &rng) }
        : mutate(seeds.randomElement(using: &rng)!)
    // Feed in random-sized chunks, like RFCOMM reads.
    var rest = input[...]
    while !rest.isEmpty {
        let n = Int.random(in: 1...max(1, rest.count), using: &rng)
        for m in fp.feed(Array(rest.prefix(n))) {
            parsed += 1
            check(m.payload.count <= Frame.maxPayload, "payload over cap")
            switch decode(m) {
            case let .battery(l, r, c)?:
                decoded += 1
                for b in [l, r, c].compactMap({ $0 }) { check((0...100).contains(b.level), "battery out of range") }
            case let .firmware(s)?:
                decoded += 1
                check(s.count <= 32 && s.unicodeScalars.allSatisfy { (0x20...0x7e).contains($0.value) }, "unsafe firmware string")
            case .some: decoded += 1
            case nil: break
            }
        }
        maxSeen = max(maxSeen, fp.buffer.count)
        check(fp.buffer.count <= FrameParser.maxBuffer, "buffer exceeded bound: \(fp.buffer.count)")
        rest = rest.dropFirst(n)
    }
    if i % 1000 == 0 { fp.reset() }
}
let secs = String(format: "%.1f", Date().timeIntervalSince(t0))
print("fuzz: \(iterations) inputs, \(parsed) frames, \(decoded) decoded, max buffer \(maxSeen)/\(FrameParser.maxBuffer) bytes, \(secs)s, " +
      (failures == 0 ? "no crashes or violations" : "\(failures) violations"))
exit(failures == 0 ? 0 : 1)
