import DDC
import SwiftUI

/// The status bar panel: one line per control in Control Center style groups, all visible at once.
struct Panel: View {
    @ObservedObject var model: Model
    @ObservedObject private var input: InputSwitch
    @State private var naming: Bool
    @State private var newName = ""
    @FocusState private var nameFocused: Bool

    init(model: Model, naming: Bool = false) {
        self.model = model
        input = model.input
        _naming = State(initialValue: naming)
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            if let error = model.powerError { note(error) }
            if model.status == .missing {
                missing
            } else {
                controls
                    .disabled(model.status == .loading || !model.isOn || model.isChangingPower)
                    .opacity(model.isOn ? 1 : 0.75)
            }
            inputStatus
            if naming { nameField } else { footer }
            if let error = model.loginError { note(error) }
        }
        .padding(12)
        .frame(width: 300)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 8) {
            Text("iMac 5K").font(.headline)
            Spacer()
            if model.isChangingPower || model.status == .loading {
                ProgressView().controlSize(.mini)
            } else if !model.isOn {
                Text("Off").foregroundStyle(.secondary)
            }
            Button { model.setPower(!model.isOn) } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(model.isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .frame(width: 26, height: 26)
                    .background(model.isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: .circle)
                    .contentShape(.circle)
            }
                .buttonStyle(.plain)
                .accessibilityLabel(model.isOn ? "Turn iMac screen off" : "Turn iMac screen on")
                .disabled(model.status != .connected || model.isChangingPower)
                .help(model.isOn ? "Turn the iMac screen off" : "Turn the iMac screen on")
        }
        .padding(.horizontal, 4)
        .frame(height: 26)
    }

    private var controls: some View {
        VStack(spacing: 8) {
            Group5K {
                row(.brightness, "Brightness", "sun.max")
                Divider()
                HStack {
                    Text("Follow Studio Display")
                    Spacer()
                    Toggle("Follow Studio Display", isOn: Binding(get: { model.following }, set: model.setFollowing))
                        .toggleStyle(.switch).controlSize(.mini).labelsHidden()
                        .disabled(model.studio == nil && !model.following)
                }
                .frame(height: 30)
                .help("While this is on, the brightness slider sets how much brighter or dimmer this screen stays")
            }
            Group5K {
                row(.contrast, "Contrast", "circle.lefthalf.filled")
                trim("Warmth", "thermometer.medium", \.warmth, [.blue, .gray.opacity(0.5), .orange])
                trim("Tint", "drop", \.tint, [.green, .gray.opacity(0.5), .pink])
            }
            Group5K { row(.volume, "Volume", "speaker.wave.2") }
        }
    }

    private var missing: some View {
        Group5K {
            VStack(alignment: .leading, spacing: 8) {
                Text("Monitor not found. Check that it is on and connected to this Mac.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Try Again") { model.reconnect() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text("Preset")
            Spacer()
            Menu(model.presets.first { $0.look == model.look }?.name ?? "Custom") {
                ForEach(model.presets) { preset in
                    Toggle(preset.name, isOn: Binding(get: { preset.look == model.look }, set: { _ in model.apply(preset.look) }))
                }
                Divider()
                Button("Save Current Look…") { newName = ""; naming = true }
                if !model.presets.isEmpty {
                    Menu("Delete") {
                        ForEach(model.presets) { preset in Button(preset.name) { model.deletePreset(preset) } }
                    }
                }
            }
            .fixedSize()
            .disabled(model.look == nil || !model.isOn)
            Menu {
                Menu("Input") {
                    ForEach(Input.allCases) { option in
                        Toggle(option.name, isOn: Binding(get: { option == input.current }, set: { _ in input.change(to: option) }))
                    }
                }
                .disabled(input.current == nil || input.isBusy || !model.isOn)
                Button("Reset Color") { model.color = ColorTrim() }
                Divider()
                Toggle("Open at Login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
                Button("Quit Monitor Controls") { NSApplication.shared.terminate(nil) }
            } label: { Image(systemName: "ellipsis") }
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More")
        }
        .padding(.leading, 4)
    }

    private var nameField: some View {
        HStack(spacing: 6) {
            TextField("Preset name", text: $newName)
                .textFieldStyle(.roundedBorder).focused($nameFocused)
                .onSubmit(savePreset).onAppear { nameFocused = true }
            Button("Cancel") { naming = false }
            Button(model.presets.contains { $0.name == trimmedName } ? "Replace" : "Save", action: savePreset)
                .buttonStyle(.borderedProminent).disabled(trimmedName.isEmpty)
        }
    }

    /// Only takes space during a switch, and stays reachable if the monitor stops answering.
    @ViewBuilder private var inputStatus: some View {
        switch input.state {
        case .idle: EmptyView()
        case .confirming(let seconds):
            HStack(spacing: 6) {
                Text("Back in \(seconds) s").monospacedDigit()
                Spacer()
                Button("Switch Back") { input.returnNow() }
                Button("Keep Input") { input.keep() }.buttonStyle(.borderedProminent)
            }
            .padding(.leading, 4)
        case .returning: note("Switching back…")
        case .failed(let message): note(message)
        }
    }

    // MARK: Pieces

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
    }

    private func line<S: View>(_ title: String, _ icon: String, _ value: String, @ViewBuilder _ slider: () -> S) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 16)
            Text(title).frame(width: 66, alignment: .leading)
            slider()
            Text(value).monospacedDigit().foregroundStyle(.secondary).frame(width: 28, alignment: .trailing)
        }
        .frame(height: 30)
    }

    private func row(_ setting: Setting, _ title: String, _ icon: String) -> some View {
        line(title, icon, model.values[setting].map(String.init) ?? "–") {
            Slider(value: Binding(
                get: { Double(model.values[setting] ?? 0) },
                set: { model.set(setting, to: Int($0.rounded())) }
            ), in: 0...100)
            .controlSize(.small).accessibilityLabel(title)
        }
        .disabled(model.values[setting] == nil)
    }

    private func trim(_ title: String, _ icon: String, _ key: WritableKeyPath<ColorTrim, Int>, _ colors: [Color]) -> some View {
        line(title, icon, model.color[keyPath: key].formatted()) {
            GradientSlider(title: title, colors: colors, value: Binding(
                get: { model.color[keyPath: key] }, set: { model.color[keyPath: key] = $0 }
            ))
        }
        .help("Double-click to reset")
    }

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespaces) }

    private func savePreset() {
        guard !trimmedName.isEmpty else { return }
        model.savePreset(named: trimmedName)
        naming = false
    }
}

private struct Group5K<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
    }
}

/// A -50 to 50 slider whose track shows what each end does to the color.
private struct GradientSlider: View {
    let title: String
    let colors: [Color]
    @Binding var value: Int
    private let knob = CGSize(width: 16, height: 16)

    var body: some View {
        GeometryReader { box in
            let travel = box.size.width - knob.width
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)).frame(height: 4)
                Capsule().fill(.white).shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                    .frame(width: knob.width, height: knob.height)
                    .offset(x: travel * CGFloat(value + 50) / 100)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let part = (drag.location.x - knob.width / 2) / travel
                value = Int((min(1, max(0, part)) * 100).rounded()) - 50
            })
            .simultaneousGesture(TapGesture(count: 2).onEnded { value = 0 })
        }
        .frame(height: 20)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0) }), in: -50...50) { Text(title) }
        }
    }
}
