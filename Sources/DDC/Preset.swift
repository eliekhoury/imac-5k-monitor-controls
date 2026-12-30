/// Everything that decides how the screen looks. Volume is left out on purpose.
public struct Look: Codable, Equatable, Sendable {
    /// Set when the brightness is fixed.
    public var brightness: Int?
    /// Set when following the Studio Display: the distance kept from it.
    public var followOffset: Int?
    public var contrast: Int
    public var color: ColorTrim

    public init(brightness: Int?, followOffset: Int?, contrast: Int, color: ColorTrim) {
        self.brightness = brightness
        self.followOffset = followOffset
        self.contrast = contrast
        self.color = color
    }
}

public struct Preset: Codable, Equatable, Identifiable, Sendable {
    public var name: String
    public var look: Look
    public var id: String { name }

    public init(name: String, look: Look) {
        self.name = name
        self.look = look
    }
}

extension Array where Element == Preset {
    /// Adds a preset, or replaces the one with the same name.
    public mutating func save(_ preset: Preset) {
        if let i = firstIndex(where: { $0.name == preset.name }) { self[i] = preset } else { append(preset) }
    }
}
