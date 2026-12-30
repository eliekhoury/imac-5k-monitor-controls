import CoreGraphics
import Foundation

/// Reads the Studio Display's brightness (0 to 100) through Apple's private DisplayServices.
enum StudioDisplay {
    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private static let getter: Getter? = {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let h = dlopen(path, RTLD_LAZY), let f = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(f, to: Getter.self)
    }()

    static func brightness() -> Int? {
        guard let getter else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        for id in ids.prefix(Int(count)) where CGDisplayVendorNumber(id) == 0x610 && CGDisplayIsBuiltin(id) == 0 {
            var value: Float = 0
            if getter(id, &value) == 0 { return Int((value * 100).rounded()) }
        }
        return nil
    }
}
