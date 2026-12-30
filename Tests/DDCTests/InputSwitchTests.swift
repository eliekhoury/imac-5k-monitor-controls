import XCTest
@testable import DDC
@testable import MonitorControls

/// A monitor that can stop answering for a number of writes after its input changes.
private final class FakeMonitor: MonitorLink, @unchecked Sendable {
    private let lock = NSLock()
    private var value = 15, writes = 0, failures = 0, silent = 0
    let dropAfterSwitch: Int, quietReads: Int
    init(dropAfterSwitch: Int = 0, quietReads: Int = 0) {
        self.dropAfterSwitch = dropAfterSwitch
        self.quietReads = quietReads
    }
    var input: Int { lock.withLock { value } }

    func reconnect() {}
    func readAll(_ settings: [Setting], done: @escaping @Sendable ([Setting: Reading]) -> Void) {
        let quiet = lock.withLock { () -> Bool in
            silent -= 1
            return silent >= 0
        }
        done(quiet ? [:] : [.input: Reading(current: input, max: 3)])
    }
    func set(_ setting: Setting, to new: Int, done: @escaping @Sendable (Bool) -> Void) {
        done(lock.withLock {
            writes += 1
            if writes > 1, failures < dropAfterSwitch { failures += 1; return false }
            value = new
            silent = quietReads
            return true
        })
    }
}

@MainActor
final class InputSwitchTests: XCTestCase {
    private func make(_ fake: FakeMonitor) -> InputSwitch {
        let s = InputSwitch(monitor: fake, second: .milliseconds(10))
        s.update(15)
        return s
    }

    private func settle(_ s: InputSwitch) async {
        for _ in 0..<600 where s.isBusy { try? await Task.sleep(for: .milliseconds(10)) }
    }

    func testReturnsByItself() async {
        let fake = FakeMonitor(), s = make(fake)
        s.change(to: .hdmi1)
        try? await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(fake.input, 17)
        await settle(s)
        XCTAssertEqual(fake.input, 15)
        XCTAssertEqual(s.current, .displayPort1)
        XCTAssertEqual(s.state, .idle)
    }

    func testReturnsAfterConnectionDrops() async {
        let fake = FakeMonitor(dropAfterSwitch: 5), s = make(fake)
        s.change(to: .hdmi1)
        await settle(s)
        XCTAssertEqual(fake.input, 15)
        XCTAssertEqual(s.state, .idle)
    }

    func testWaitsOutTheSilenceAfterACommand() async {
        let fake = FakeMonitor(quietReads: 8), s = make(fake)
        s.change(to: .hdmi1)
        await settle(s)
        XCTAssertEqual(fake.input, 15)
        XCTAssertEqual(s.state, .idle)
    }

    func testKeepStays() async {
        let fake = FakeMonitor(), s = make(fake)
        s.change(to: .displayPort2)
        try? await Task.sleep(for: .milliseconds(30))
        s.keep()
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(fake.input, 16)
        XCTAssertEqual(s.current, .displayPort2)
        XCTAssertEqual(s.state, .idle)
    }

    func testSaysSoWhenItCannotReturn() async {
        let fake = FakeMonitor(dropAfterSwitch: .max), s = make(fake)
        s.change(to: .hdmi2)
        await settle(s)
        guard case .failed = s.state else { return XCTFail("\(s.state)") }
    }
}

private final class PowerMonitor: MonitorLink, @unchecked Sendable {
    private let lock = NSLock()
    private var ignored: Int
    private var state = 1
    init(ignoring: Int = 0) { ignored = ignoring }
    var power: Int { lock.withLock { state } }

    func reconnect() {}
    func readAll(_ settings: [Setting], done: @escaping @Sendable ([Setting: Reading]) -> Void) {
        done([.power: Reading(current: power, max: 5)])
    }
    func set(_ setting: Setting, to new: Int, done: @escaping @Sendable (Bool) -> Void) {
        lock.withLock {
            guard setting == .power else { return }
            if ignored > 0 { ignored -= 1 } else { state = new == 4 ? 2 : new }  // the board reports standby as 2
        }
        done(true)
    }
}

@MainActor
final class PowerTests: XCTestCase {
    private func settle(_ m: Model) async {
        for _ in 0..<300 where m.isChangingPower { try? await Task.sleep(for: .milliseconds(10)) }
    }

    func testOffThenOn() async {
        let fake = PowerMonitor(ignoring: 2), m = Model(monitor: fake, second: .milliseconds(5))
        m.setPower(false)
        await settle(m)
        XCTAssertEqual(fake.power, 2)
        XCTAssertFalse(m.isOn)
        m.setPower(true)
        await settle(m)
        XCTAssertEqual(fake.power, 1)
        XCTAssertTrue(m.isOn)
        XCTAssertNil(m.powerError)
    }

    func testSaysSoWhenIgnored() async {
        let m = Model(monitor: PowerMonitor(ignoring: .max), second: .milliseconds(5))
        m.setPower(false)
        await settle(m)
        XCTAssertTrue(m.isOn)
        XCTAssertNotNil(m.powerError)
    }
}
