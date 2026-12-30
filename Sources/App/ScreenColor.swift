import CoreGraphics
import DDC

/// Applies a color trim to the converted iMac only. macOS undoes it when the app quits.
enum ScreenColor {
    @discardableResult static func apply(_ trim: ColorTrim) -> Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success,
              let id = ids.prefix(Int(count)).first(where: { CGDisplayVendorNumber($0) == 0x4CF4 }) else { return false }
        let g = trim.gains
        return CGSetDisplayTransferByFormula(id, 0, g.red, 1, 0, g.green, 1, 0, g.blue, 1) == .success
    }
}
