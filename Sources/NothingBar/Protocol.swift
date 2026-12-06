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

