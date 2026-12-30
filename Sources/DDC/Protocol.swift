import Foundation

/// The monitor settings this app uses, by their DDC/CI (MCCS) code.
public enum Setting: UInt8, CaseIterable, Sendable {
    case brightness = 0x10
    case contrast = 0x12
    case volume = 0x62
    case input = 0x60
    case power = 0xD6

    public var name: String { String(describing: self) }
    public init?(name: String) {
        guard let match = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = match
    }
}

/// Power values this board takes. It keeps listening in standby, so it can be woken again;
/// its full "off" (5) is left out because nothing shows that it can.
public enum Power {
    public static let on = 1
    public static let standby = 4
}

public struct Reading: Equatable, Sendable {
    public let current: Int
    public let max: Int

    public init(current: Int, max: Int) {
        self.current = current
        self.max = max
    }
}

/// Builds and checks DDC/CI messages. No hardware access.
public enum Packet {
    static let addressSeed: UInt8 = 0x6E ^ 0x51
    static let replySeed: UInt8 = 0x50

    public static func read(_ code: UInt8) -> [UInt8] { sealed([0x82, 0x01, code]) }

    public static func write(_ code: UInt8, value: Int) -> [UInt8] {
        let v = UInt16(clamping: value)
        return sealed([0x84, 0x03, code, UInt8(v >> 8), UInt8(v & 0xFF)])
    }

    /// Nil unless the reply is intact, is for `code`, and the monitor supports it.
    public static func parse(_ reply: [UInt8], for code: UInt8) -> Reading? {
        guard reply.count >= 11, reply[2] == 0x02, reply[3] == 0, reply[4] == code,
              reply[0..<10].reduce(replySeed, ^) == reply[10] else { return nil }
        return Reading(current: Int(reply[8]) << 8 | Int(reply[9]),
                       max: Int(reply[6]) << 8 | Int(reply[7]))
    }

    private static func sealed(_ body: [UInt8]) -> [UInt8] { body + [body.reduce(addressSeed, ^)] }
}

/// Keeps the converted iMac a fixed distance from the Studio Display's brightness.
public enum Follow {
    public static func offset(own: Int, studio: Int) -> Int { own - studio }
    public static func target(studio: Int, offset: Int) -> Int { min(100, max(0, studio + offset)) }
}
