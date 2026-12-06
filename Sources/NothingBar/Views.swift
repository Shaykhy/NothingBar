import SwiftUI
import ServiceManagement

// MARK: - UI

/// A segmented control that fills the panel's width (the native one keeps its intrinsic size).
struct Segmented<T: Equatable>: View {
    var name: String
    var options: [(String, T)]
    var selection: T
    var onSelect: (T) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let (title, value) = options[i], on = value == selection
                Button { onSelect(value) } label: {
                    Text(title)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(on ? Color.primary.opacity(0.18) : .clear)
                            .shadow(color: .black.opacity(on ? 0.15 : 0), radius: 1, y: 0.5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(name))
    }
}

/// A switch drawn in SwiftUI (matches the system look, and renders correctly in screenshots).
struct PillSwitch: ToggleStyle {
    var accessibilityName: String
    func makeBody(configuration: Configuration) -> some View {
        Capsule()
            .fill(configuration.isOn ? nothingRed : Color.primary.opacity(0.15))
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

enum BatteryArt { case bud(Side), chargingCase }

/// A bud or the case drawn on the display card, with its battery level underneath.
struct BatteryCell: View {
    let label: String; let art: BatteryArt; let bat: Battery?
    var body: some View {
        VStack(spacing: 8) {
            Group {
                switch art {
                case .bud(let side): BudView(side: side, dimmed: bat == nil).frame(height: 74)
                case .chargingCase: CaseView().opacity(bat == nil ? 0.35 : 1).frame(height: 60).frame(height: 74, alignment: .bottom)
                }
            }
            Text(label).font(.caption).foregroundStyle(.white.opacity(0.55))
            HStack(spacing: 3) {
                if let b = bat {
                    if b.charging { Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(.green) }
                    Text("\(b.level)%").font(.system(size: 15, weight: .semibold).monospacedDigit())
                } else {
                    Text("—").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.35))
                }
            }
            .foregroundStyle(.white)
            Capsule().fill(.white.opacity(0.14)).frame(width: 40, height: 3)
                .overlay(alignment: .leading) {
                    Capsule().fill(color).frame(width: 40 * CGFloat(bat?.level ?? 0) / 100, height: 3)
                }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
    var color: Color {
        guard let b = bat else { return .clear }
        if b.charging { return .green }
        return b.level <= 15 ? nothingRed : (b.level <= 30 ? .orange : .white)
    }
}

struct ModeButton: View {
    let title: String; let symbol: String; let selected: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    Circle().fill(selected ? nothingRed : Color.primary.opacity(0.1)).frame(width: 40, height: 40)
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
                // Black "display case" card, like Nothing's own app, so the white buds stand out.
                HStack(alignment: .bottom, spacing: 0) {
                    BatteryCell(label: "Left", art: .bud(.left), bat: m.left)
                    BatteryCell(label: "Right", art: .bud(.right), bat: m.right)
                    BatteryCell(label: "Case", art: .chargingCase, bat: m.caseBat)
                }
                .padding(.top, 16).padding(.bottom, 14)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.08)))
                .environment(\.colorScheme, .dark)

                Group {
                    SectionHeader(text: "Noise Control")
                    HStack {
                        ModeButton(title: "Off", symbol: "person.fill", selected: m.noise == .off) { m.setNoise(.off) }
                        ModeButton(title: "Transparency", symbol: "ear", selected: m.noise == .transparency) { m.setNoise(.transparency) }
                        ModeButton(title: "ANC", symbol: "person.wave.2.fill", selected: m.noise?.isANC == true) {
                            m.setNoise(m.noise == .ancLow ? .ancLow : .ancHigh)
                        }
                    }
                    if m.noise?.isANC == true {
                        Segmented(name: "ANC strength", options: [("Low", Noise.ancLow), ("High", Noise.ancHigh)],
                                  selection: m.noise ?? .ancHigh) { m.setNoise($0) }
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
                        .frame(maxWidth: .infinity)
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

