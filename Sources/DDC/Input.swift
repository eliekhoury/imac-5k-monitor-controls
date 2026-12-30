/// The inputs this board lists, by their DDC/CI value.
public enum Input: Int, CaseIterable, Identifiable, Sendable {
    case displayPort1 = 15, displayPort2 = 16, hdmi1 = 17, hdmi2 = 18

    public var id: Int { rawValue }
    public var name: String {
        switch self {
        case .displayPort1: "DisplayPort 1"
        case .displayPort2: "DisplayPort 2"
        case .hdmi1: "HDMI 1"
        case .hdmi2: "HDMI 2"
        }
    }
}

/// What the app needs from a monitor, so tests can stand in for the real one.
public protocol MonitorLink: Sendable {
    func reconnect()
    func readAll(_ settings: [Setting], done: @escaping @Sendable ([Setting: Reading]) -> Void)
    func set(_ setting: Setting, to value: Int, done: @escaping @Sendable (Bool) -> Void)
}
