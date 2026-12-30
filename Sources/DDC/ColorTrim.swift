/// A color shift applied by the Mac, because the board reverts its own red, green and
/// blue values within a second. Both values run from -50 to 50.
public struct ColorTrim: Codable, Equatable, Sendable {
    public var warmth: Int  // negative is cooler
    public var tint: Int    // negative is greener, positive is pinker

    public init(warmth: Int = 0, tint: Int = 0) {
        self.warmth = warmth
        self.tint = tint
    }

    /// Channel levels, scaled so the strongest is 1: nothing clips, white only gets slightly dimmer.
    public var gains: (red: Float, green: Float, blue: Float) {
        let w = Float(warmth) / 200, t = Float(tint) / 200
        let r = 1 + w, g = 1 - t, b = 1 - w
        let top = max(r, g, b)
        return (r / top, g / top, b / top)
    }
}
