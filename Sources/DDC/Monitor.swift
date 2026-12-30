import Foundation
import IOKit

// Private IOKit calls: the only route to the monitor's control channel on Apple silicon.
@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(_ a: CFAllocator?, _ s: io_service_t) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOAVServiceCopyEDID")
private func IOAVServiceCopyEDID(_ s: CFTypeRef, _ out: UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
@_silgen_name("IOAVServiceReadI2C")
private func IOAVServiceReadI2C(_ s: CFTypeRef, _ chip: UInt32, _ offset: UInt32, _ buf: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn
@_silgen_name("IOAVServiceWriteI2C")
private func IOAVServiceWriteI2C(_ s: CFTypeRef, _ chip: UInt32, _ offset: UInt32, _ buf: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn

/// Talks to the converted iMac. All traffic runs on one queue; only the newest
/// value per setting is sent, so dragging a slider never builds a backlog.
public final class Monitor: MonitorLink, @unchecked Sendable {
    /// Manufacturer bytes in the EDID of the StoneTaskin board ("SGT").
    static let vendor: [UInt8] = [0x4C, 0xF4]

    private let queue = DispatchQueue(label: "monitor.ddc", qos: .userInitiated)
    private var service: CFTypeRef?            // queue only
    private let lock = NSLock()
    private var pending: [Setting: Int] = [:]  // lock

    public init() {}

    /// Forget the connection, for example after displays change. The next call finds it again.
    public func reconnect() { queue.async { self.service = nil } }

    public func readAll(_ settings: [Setting], done: @escaping @Sendable ([Setting: Reading]) -> Void) {
        queue.async {
            var found: [Setting: Reading] = [:]
            for s in settings {
                if let r = self.read(s) { found[s] = r } else if found.isEmpty { break }
            }
            done(found)
        }
    }

    public func set(_ setting: Setting, to value: Int, done: @escaping @Sendable (Bool) -> Void = { _ in }) {
        lock.lock()
        pending[setting] = value
        lock.unlock()
        queue.async {
            self.lock.lock()
            let newest = self.pending.removeValue(forKey: setting)
            self.lock.unlock()
            guard let newest else { return done(true) }  // an earlier job already sent it
            done(self.write(setting, newest))
        }
    }

    // MARK: Queue only

    private func connect() -> CFTypeRef? {
        if let service { return service }
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(it) }
        while case let entry = IOIteratorNext(it), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let s = IOAVServiceCreateWithService(nil, entry)?.takeRetainedValue() else { continue }
            var raw: Unmanaged<CFData>?
            guard IOAVServiceCopyEDID(s, &raw) == KERN_SUCCESS, let raw else { continue }
            let edid = [UInt8](raw.takeRetainedValue() as Data)
            if edid.count > 9, Array(edid[8...9]) == Self.vendor {
                service = s
                return s
            }
        }
        return nil
    }

    private func read(_ setting: Setting) -> Reading? {
        for _ in 0..<4 {
            guard let s = connect() else { return nil }
            var out = Packet.read(setting.rawValue)
            var reply = [UInt8](repeating: 0, count: 12)
            let wrote = IOAVServiceWriteI2C(s, 0x37, 0x51, &out, UInt32(out.count))
            usleep(50_000)
            let got = IOAVServiceReadI2C(s, 0x37, 0x51, &reply, 11)
            usleep(20_000)
            if wrote == KERN_SUCCESS, got == KERN_SUCCESS,
               let r = Packet.parse(reply, for: setting.rawValue) { return r }
            if wrote != KERN_SUCCESS { service = nil }
        }
        return nil
    }

    private func write(_ setting: Setting, _ value: Int) -> Bool {
        for _ in 0..<3 {
            guard let s = connect() else { return false }
            var out = Packet.write(setting.rawValue, value: value)
            let status = IOAVServiceWriteI2C(s, 0x37, 0x51, &out, UInt32(out.count))
            usleep(50_000)
            if status == KERN_SUCCESS { return true }
            service = nil
        }
        return false
    }
}
