import AppKit
import DDC
import ServiceManagement

@MainActor
final class Model: ObservableObject {
    enum Status { case loading, connected, missing }

    @Published private(set) var status = Status.loading
    @Published private(set) var values: [Setting: Int] = [:]
    @Published private(set) var following = UserDefaults.standard.bool(forKey: "following")
    @Published private(set) var studio: Int?
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var loginError: String?

    @Published private(set) var isOn = true
    @Published private(set) var isChangingPower = false
    @Published private(set) var powerError: String?

    let input: InputSwitch
    private let monitor: MonitorLink
    @Published private var offset = UserDefaults.standard.integer(forKey: "offset")
    private var timer: Timer?
    private var edits = 0
    private var ticksMissing = 0

    @Published var color = ColorTrim(warmth: UserDefaults.standard.integer(forKey: "warmth"),
                                     tint: UserDefaults.standard.integer(forKey: "tint")) {
        didSet {
            guard color != oldValue else { return }
            UserDefaults.standard.set(color.warmth, forKey: "warmth")
            UserDefaults.standard.set(color.tint, forKey: "tint")
            ScreenColor.apply(color)
        }
    }

    @Published private(set) var presets: [Preset] = UserDefaults.standard.data(forKey: "presets")
        .flatMap { try? JSONDecoder().decode([Preset].self, from: $0) } ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(presets), forKey: "presets") }
    }

    private let second: Duration

    init(monitor: MonitorLink = Monitor(), second: Duration = .seconds(1)) {
        self.monitor = monitor
        self.second = second
        input = InputSwitch(monitor: monitor)
    }

    /// The look on screen now, or nil until the monitor has answered.
    var look: Look? {
        guard let brightness = values[.brightness], let contrast = values[.contrast] else { return nil }
        return Look(brightness: following ? nil : brightness, followOffset: following ? offset : nil,
                    contrast: contrast, color: color)
    }

    func savePreset(named name: String) {
        guard let look else { return }
        presets.save(Preset(name: name, look: look))
    }

    func deletePreset(_ preset: Preset) { presets.removeAll { $0.name == preset.name } }

    func apply(_ look: Look) {
        following = look.followOffset != nil
        UserDefaults.standard.set(following, forKey: "following")
        if let new = look.followOffset {
            offset = new
            UserDefaults.standard.set(new, forKey: "offset")
        }
        updateTimer()
        if let brightness = look.brightness { set(.brightness, to: brightness) }
        set(.contrast, to: look.contrast)
        color = look.color
        follow()
    }

    func start() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.reconnect(); self?.reapplyColor() } }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.reconnect(); self?.reapplyColor() } }
        updateTimer()
        refresh()
        reapplyColor()
    }

    /// macOS drops the color shift when displays change or wake, sometimes a moment later.
    private func reapplyColor() {
        ScreenColor.apply(color)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { ScreenColor.apply(self.color) }
    }

    func reconnect() {
        monitor.reconnect()
        refresh()
    }

    func refresh() {
        opensAtLogin = SMAppService.mainApp.status == .enabled
        studio = StudioDisplay.brightness()
        let before = edits
        monitor.readAll(Setting.allCases) { found in
            Task { @MainActor in
                self.status = found.isEmpty ? .missing : .connected
                self.input.update(found[.input]?.current)
                if !self.isChangingPower, let power = found[.power] { self.isOn = power.current == Power.on }
                // Skip a reading that a slider move has overtaken.
                if self.edits == before { self.values.merge(found.mapValues(\.current)) { $1 } }
                self.follow()
            }
        }
    }

    func set(_ setting: Setting, to value: Int) {
        guard values[setting] != value else { return }
        send(setting, value)
        if setting == .brightness, following, let studio {
            offset = Follow.offset(own: value, studio: studio)
            UserDefaults.standard.set(offset, forKey: "offset")
        }
    }

    /// Turns the screen off or on, resending until the monitor reports the new state.
    func setPower(_ on: Bool) {
        guard !isChangingPower, on != isOn else { return }
        isChangingPower = true
        isOn = on
        powerError = nil
        Task {
            var done = false
            for _ in 0..<6 where !done {
                monitor.reconnect()
                await write(.power, on ? Power.on : Power.standby)
                try? await Task.sleep(for: second)
                if let now = await readPower() { done = (now == Power.on) == on }
            }
            isChangingPower = false
            if done {
                if on { refresh(); reapplyColor() }
            } else {
                isOn = !on
                powerError = on ? "The screen didn't wake. Press the power button on the monitor."
                                : "The screen didn't turn off."
            }
        }
    }

    private func write(_ setting: Setting, _ value: Int) async {
        await withCheckedContinuation { c in monitor.set(setting, to: value) { _ in c.resume() } }
    }

    private func readPower() async -> Int? {
        await withCheckedContinuation { c in monitor.readAll([.power]) { c.resume(returning: $0[.power]?.current) } }
    }

    func setFollowing(_ on: Bool) {
        studio = StudioDisplay.brightness()
        if on, let studio, let own = values[.brightness] {
            offset = Follow.offset(own: own, studio: studio)
            UserDefaults.standard.set(offset, forKey: "offset")
        }
        following = on
        UserDefaults.standard.set(on, forKey: "following")
        updateTimer()
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func send(_ setting: Setting, _ value: Int) {
        edits += 1
        values[setting] = value
        monitor.set(setting, to: value) { ok in
            if !ok { Task { @MainActor in self.status = .missing } }
        }
    }

    private func updateTimer() {
        timer?.invalidate()
        timer = nil
        guard following else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// While following, look for a lost monitor every five seconds (it can be slow to wake).
    private func tick() {
        guard status == .missing else { ticksMissing = 0; return follow() }
        ticksMissing += 1
        if ticksMissing % 5 == 0 { reconnect() }
    }

    private func follow() {
        guard following, isOn, !isChangingPower, status == .connected, let now = StudioDisplay.brightness() else { return }
        if studio != now { studio = now }
        let target = Follow.target(studio: now, offset: offset)
        if values[.brightness] != target { send(.brightness, target) }
    }
}
