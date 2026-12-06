import SwiftUI
import ServiceManagement

// MARK: - UI

/// A switch drawn in SwiftUI (matches the system look, and renders correctly in screenshots).
struct PillSwitch: ToggleStyle {
    var accessibilityName: String
    func makeBody(configuration: Configuration) -> some View {
        Capsule()
            .fill(configuration.isOn ? Color.accentColor : Color.primary.opacity(0.15))
            .frame(width: 34, height: 20)
            .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                    .padding(2)
            }
            .contentShape(Capsule())
            .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { configuration.isOn.toggle() } }
            .accessibilityElement()
            .accessibilityLabel(Text(accessibilityName))
            .accessibilityValue(configuration.isOn ? "On" : "Off")
            .accessibilityAddTraits(.isButton)
    }
}

struct BatteryCell: View {
    let label: String; let symbol: String; let bat: Battery?
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 26, weight: .regular)).frame(height: 30)
            Text(label).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 3) {
                if let b = bat {
                    if b.charging { Image(systemName: "bolt.fill").font(.caption2).foregroundStyle(.green) }
                    Text("\(b.level)%").font(.callout.monospacedDigit())
                } else { Text("—").font(.callout).foregroundStyle(.tertiary) }
            }
            Capsule().fill(.quaternary).frame(width: 44, height: 4)
                .overlay(alignment: .leading) {
                    Capsule().fill(color).frame(width: 44 * CGFloat(bat?.level ?? 0) / 100, height: 4)
                }
        }
        .frame(maxWidth: .infinity)
    }
    var color: Color {
        guard let b = bat else { return .clear }
        if b.charging { return .green }
        return b.level <= 15 ? .red : (b.level <= 30 ? .orange : .primary)
    }
}

struct ModeButton: View {
    let title: String; let symbol: String; let selected: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    Circle().fill(selected ? Color.accentColor : Color.primary.opacity(0.1)).frame(width: 40, height: 40)
                    Image(systemName: symbol).font(.system(size: 16, weight: .medium))
                        .foregroundStyle(selected ? .white : .primary)
                }
                Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1).fixedSize()
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }
}

struct SectionHeader: View {
    let text: String
    var body: some View { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading) }
}

struct PanelView: View {
    @EnvironmentObject var m: EarModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.deviceName).font(.headline)
                    Text(m.status).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Circle().fill(m.controlReady ? .green : (m.audioConnected ? .orange : .gray)).frame(width: 8, height: 8)
            }

            if m.audioConnected {
                HStack {
                    BatteryCell(label: "Left", symbol: "l.circle", bat: m.left)
                    BatteryCell(label: "Right", symbol: "r.circle", bat: m.right)
                    BatteryCell(label: "Case", symbol: "earbuds.case", bat: m.caseBat)
                }
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))

                Group {
                    SectionHeader(text: "Noise Control")
                    HStack {
                        ModeButton(title: "Off", symbol: "person.fill", selected: m.noise == .off) { m.setNoise(.off) }
                        ModeButton(title: "Transparency", symbol: "ear", selected: m.noise == .transparency) { m.setNoise(.transparency) }
                        ModeButton(title: "Noise Cancel", symbol: "person.wave.2.fill", selected: m.noise?.isANC == true) {
                            m.setNoise(m.noise == .ancLow ? .ancLow : .ancHigh)
                        }
                    }
                    if m.noise?.isANC == true {
                        Picker("Strength", selection: Binding(get: { m.noise ?? .ancHigh }, set: { m.setNoise($0) })) {
                            Text("Low").tag(Noise.ancLow); Text("High").tag(Noise.ancHigh)
                        }.pickerStyle(.segmented).labelsHidden()
                    }
                }

                Divider()

                HStack {
                    Text("Equalizer")
                    Spacer()
                    Picker("", selection: Binding(get: { m.eq ?? .balanced }, set: { m.setEQ($0) })) {
                        ForEach(EQ.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().fixedSize()
                }
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Low Latency Mode")
                        Text("For games and video").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Low Latency Mode", isOn: Binding(get: { m.lowLatency ?? false }, set: { m.setLowLatency($0) }))
                        .toggleStyle(PillSwitch(accessibilityName: "Low Latency Mode")).labelsHidden()
                }

                Button { m.toggleRing() } label: {
                    Label(m.ringing ? "Stop Sound" : "Play Sound to Find", systemImage: m.ringing ? "speaker.slash" : "speaker.wave.3")
                }
            } else {
                Text("Connect your earbuds in Bluetooth settings to control them here.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Open at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                        catch { log("login item: \(error)"); launchAtLogin = SMAppService.mainApp.status == .enabled }
                    }
                HStack {
                    Button("Bluetooth Settings…") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!)
                    }
                    Spacer()
                    Button("Reconnect") { m.reconnect() }
                    Button("Quit") { NSApp.terminate(nil) }
                }.buttonStyle(.link).font(.callout)
                if let fw = m.firmware { Text("Firmware \(fw)").font(.caption2).foregroundStyle(.tertiary) }
            }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear { if m.controlReady { m.refreshAll() } }
    }
}

