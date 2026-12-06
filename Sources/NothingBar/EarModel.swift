import Foundation
import IOBluetooth
import ServiceManagement

// MARK: - Model / Bluetooth

final class EarModel: NSObject, ObservableObject, IOBluetoothRFCOMMChannelDelegate {
    static let serviceUUID: [UInt8] = [0xae, 0xac, 0x4a, 0x03, 0xdf, 0xf5, 0x49, 0x8f,
                                       0x84, 0x3a, 0x34, 0x48, 0x7c, 0xf1, 0x33, 0xeb]

    @Published var deviceName = "Nothing ear (1)"
    @Published var audioConnected = false   // earbuds connected to the Mac
    @Published var controlReady = false     // our control channel is open
    @Published var status = "Looking for earbuds…"
    @Published var left: Battery?
    @Published var right: Battery?
    @Published var caseBat: Battery?
    @Published var noise: Noise?
    @Published var eq: EQ?
    @Published var lowLatency: Bool?
    @Published var firmware: String?
    @Published var ringing = false

    private var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?
    private var opening = false
    private var sdpTried = false
    private var seq: UInt8 = 0
    private var rx: [UInt8] = []
    private var timer: Timer?
    private var disconnectNote: IOBluetoothUserNotification?

    /// - Parameter demo: fills in sample values and skips Bluetooth (used to render README screenshots).
    init(demo: Bool = false) {
        super.init()
        if demo {
            audioConnected = true; controlReady = true; status = "Connected"
            left = Battery(level: 82, charging: false); right = Battery(level: 78, charging: false)
            caseBat = Battery(level: 64, charging: true)
            noise = .ancHigh; eq = .balanced; lowLatency = false; firmware = "0.6700.1.88"
            return
        }
        log("NothingBar starting")
        // First launch: register as a login item so it's always ready in the background.
        if !UserDefaults.standard.bool(forKey: "didSetupLoginItem") {
            UserDefaults.standard.set(true, forKey: "didSetupLoginItem")
            do { try SMAppService.mainApp.register(); log("registered login item") }
            catch { log("login item registration failed: \(error)") }
        }
        IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(deviceConnected(_:device:)))
        DispatchQueue.main.async { self.scanPaired() }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
    }

    var lowestBud: Int? { [left?.level, right?.level].compactMap { $0 }.min() }

    // Discovery

    // Only the ear (1) is supported: other Nothing models use different command values.
    private func isNothing(_ d: IOBluetoothDevice) -> Bool { (d.name ?? "").lowercased().contains("ear (1)") }

    private func scanPaired() {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        if let d = paired.first(where: { isNothing($0) && $0.isConnected() }) ?? paired.first(where: isNothing) {
            adopt(d)
        } else {
            status = "No Nothing ear (1) paired"
        }
    }

    private func adopt(_ d: IOBluetoothDevice) {
        device = d
        deviceName = d.name ?? "Nothing ear"
        disconnectNote?.unregister()
        disconnectNote = d.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:)))
        audioConnected = d.isConnected()
        status = audioConnected ? "Connecting…" : "Not connected"
        if audioConnected { openControl(after: 0.5) }
    }

    @objc func deviceConnected(_ n: IOBluetoothUserNotification, device d: IOBluetoothDevice) {
        guard isNothing(d) else { return }
        if d === device && controlReady { return }   // duplicate event for a link we already have
        log("earbuds connected: \(d.name ?? "?")")
        adopt(d)
    }

    @objc func deviceDisconnected(_ n: IOBluetoothUserNotification, device d: IOBluetoothDevice) {
        log("earbuds disconnected")
        audioConnected = false
        teardown()
        status = "Not connected"
        disconnectNote?.unregister(); disconnectNote = nil
        // The connect-notification registration from init() stays active, so nothing to re-register.
    }

    private func teardown() {
        channel?.setDelegate(nil); channel?.close(); channel = nil
        controlReady = false; opening = false; rx.removeAll(); ringing = false
    }

    private func tick() {
        guard let d = device else { scanPaired(); return }
        audioConnected = d.isConnected()
        if controlReady { send(Cmd.batteryGet) }
        else if audioConnected && !opening { openControl(after: 0) }
    }

    // Control channel

    private func openControl(after delay: TimeInterval) {
        guard !opening, channel == nil else { return }
        opening = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.doOpen() }
    }

    private func doOpen() {
        guard let d = device, d.isConnected() else { opening = false; return }
        let uuid = IOBluetoothSDPUUID(bytes: Self.serviceUUID, length: 16)
        var chID: BluetoothRFCOMMChannelID = 0
        if let rec = d.getServiceRecord(for: uuid), rec.getRFCOMMChannelID(&chID) == kIOReturnSuccess {
            log("control service on RFCOMM channel \(chID)")
        } else if !sdpTried {
            sdpTried = true
            log("service record not cached, running SDP query")
            d.performSDPQuery(self, uuids: [uuid])
            return   // continue in sdpQueryComplete
        } else {
            chID = 15
            log("SDP found nothing, falling back to channel 15")
        }
        var ch: IOBluetoothRFCOMMChannel?
        let r = d.openRFCOMMChannelAsync(&ch, withChannelID: chID, delegate: self)
        if r != kIOReturnSuccess {
            log(String(format: "openRFCOMMChannelAsync failed 0x%x", r))
            status = "Couldn't open control channel"
            opening = false
        } else { channel = ch }
    }

    @objc func sdpQueryComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        log(String(format: "SDP complete 0x%x", status))
        doOpen()
    }

    func rfcommChannelOpenComplete(_ ch: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        opening = false
        guard error == kIOReturnSuccess else {
            log(String(format: "channel open failed 0x%x", error))
            channel = nil
            status = "Control channel refused"
            return
        }
        log("control channel open")
        channel = ch
        controlReady = true
        status = "Connected"
        refreshAll()
    }

    func rfcommChannelClosed(_ ch: IOBluetoothRFCOMMChannel!) {
        log("control channel closed")
        channel = nil; controlReady = false; opening = false
        if audioConnected { status = "Reconnecting…"; openControl(after: 3) }
    }

    func rfcommChannelData(_ ch: IOBluetoothRFCOMMChannel!, data p: UnsafeMutableRawPointer!, length n: Int) {
        rx += Array(UnsafeBufferPointer(start: p.assumingMemoryBound(to: UInt8.self), count: n))
        parse()
    }

    // Framing

    func send(_ cmd: UInt16, _ payload: [UInt8] = []) {
        guard let ch = channel, controlReady else { return }
        seq = seq >= 250 ? 1 : seq + 1
        var f: [UInt8] = [0x55, 0x60, 0x01, UInt8(cmd & 0xff), UInt8(cmd >> 8),
                          UInt8(payload.count & 0xff), UInt8(payload.count >> 8), seq] + payload
        let c = crc16(f); f += [UInt8(c & 0xff), UInt8(c >> 8)]
        logPacket("-> \(hex(f))")
        let r = f.withUnsafeMutableBytes { ch.writeSync($0.baseAddress, length: UInt16($0.count)) }
        if r != kIOReturnSuccess { log(String(format: "write failed 0x%x", r)) }
    }

    private func parse() {
        while true {
            if let i = rx.firstIndex(of: 0x55), i > 0 { rx.removeFirst(i) } else if rx.first != 0x55 { rx.removeAll(); return }
            guard rx.count >= 8 else { return }
            let control = UInt16(rx[1]) | UInt16(rx[2]) << 8
            let len = Int(rx[5]) | Int(rx[6]) << 8
            _ = control
            guard len < 1024 else { rx.removeFirst(); continue }
            let body = 8 + len
            guard rx.count >= body else { return }
            // The ear (1) sends replies without a CRC even when the header flag says otherwise,
            // so only consume two trailing bytes if they really are this frame's CRC.
            var total = body
            if rx.count >= body + 2 {
                let c = crc16(Array(rx[0..<body]))
                if rx[body] == UInt8(c & 0xff) && rx[body + 1] == UInt8(c >> 8) { total = body + 2 }
            }
            let msg = Array(rx[0..<total]); rx.removeFirst(total)
            logPacket("<- \(hex(msg))")
            handle(UInt16(msg[3]) | UInt16(msg[4]) << 8, Array(msg[8..<(8 + len)]))
        }
    }

    private func handle(_ cmd: UInt16, _ p: [UInt8]) {
        switch cmd {
        case Cmd.batteryNtfy1, Cmd.batteryNtfy2:
            guard let count = p.first else { return }
            for i in 0..<Int(count) {
                let idx = 1 + i * 2; guard idx + 1 < p.count else { break }
                let b = Battery(level: Int(p[idx + 1] & 0x7f), charging: p[idx + 1] & 0x80 != 0)
                switch p[idx] { case 0x02: left = b; case 0x03: right = b; case 0x04: caseBat = b; default: break }
            }
        case Cmd.ancNtfy1, Cmd.ancNtfy2:
            if p.count > 1, let m = Noise(rawValue: p[1]) { noise = m }
        case Cmd.eqNtfy, Cmd.eqNtfyAlt:
            if let b = p.first, let e = EQ(rawValue: b) { eq = e }
        case Cmd.latRet, Cmd.latNtfy:
            if let b = p.first { lowLatency = b == 0x01 }
        case Cmd.fwRet:
            let s = String(bytes: p.filter { (32...126).contains($0) }, encoding: .ascii) ?? ""
            if !s.isEmpty { firmware = s }
        default: break
        }
    }

    // Commands

    func refreshAll() {
        let cmds = [Cmd.batteryGet, Cmd.ancGet, Cmd.eqGet, Cmd.eqGetAlt, Cmd.latGet, Cmd.fwGet]
        for (i, c) in cmds.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.2) { [weak self] in self?.send(c) }
        }
    }

    func setNoise(_ m: Noise) {
        noise = m
        send(Cmd.ancSet, [0x01, m.rawValue, 0x00])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.send(Cmd.ancGet) }
    }

    func setEQ(_ e: EQ) {
        eq = e
        send(Cmd.eqSet, [e.rawValue, 0x00])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.send(Cmd.eqGet) }
    }

    func setLowLatency(_ on: Bool) {
        lowLatency = on
        send(Cmd.latSet, [on ? 0x01 : 0x02, 0x00])
    }

    func toggleRing() {
        ringing.toggle()
        send(Cmd.ring, [ringing ? 0x01 : 0x00])
    }

    func reconnect() { teardown(); sdpTried = false; scanPaired() }
}

