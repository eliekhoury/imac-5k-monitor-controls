import DDC
import Foundation

/// Changes the monitor's input and changes it back unless the person confirms,
/// so an input with nothing on it can't leave them stuck on a black screen.
@MainActor
final class InputSwitch: ObservableObject {
    enum State: Equatable {
        case idle
        case confirming(secondsLeft: Int)
        case returning
        case failed(String)
    }

    @Published private(set) var state = State.idle
    @Published private(set) var current: Input?

    private let monitor: MonitorLink
    private let second: Duration
    private var home: Input?
    private var task: Task<Void, Never>?

    init(monitor: MonitorLink, second: Duration = .seconds(1)) {
        self.monitor = monitor
        self.second = second
    }

    var isBusy: Bool {
        switch state {
        case .confirming, .returning: true
        case .idle, .failed: false
        }
    }

    /// Takes in what the monitor reports, except in the middle of a switch.
    func update(_ value: Int?) {
        if !isBusy, let value, let input = Input(rawValue: value & 0xFF) { current = input }
    }

    func change(to new: Input) {
        guard !isBusy, let old = current, old != new else { return }
        home = old
        state = .confirming(secondsLeft: 10)
        task = Task {
            guard await write(new) else {
                state = .failed("The monitor didn't answer. Change the input with its own buttons.")
                return
            }
            current = new
            for left in stride(from: 10, to: 0, by: -1) {
                state = .confirming(secondsLeft: left)
                try? await Task.sleep(for: second)
                if Task.isCancelled { return }
            }
            await goHome()
        }
    }

    func keep() {
        guard case .confirming = state else { return }
        task?.cancel()
        state = .idle
    }

    func returnNow() {
        guard case .confirming = state else { return }
        task?.cancel()
        task = Task { await goHome() }
    }

    /// Keeps trying: the connection can drop for a while when the input changes. The board
    /// also goes quiet for some seconds after each input command, so after one is accepted
    /// this only listens for a while; sending again too soon would restart the silence.
    private func goHome() async {
        guard let home else { return }
        state = .returning
        var unreachable = 0, unconfirmed = 0
        while unreachable < 15, unconfirmed < 3 {
            monitor.reconnect()
            if await write(home) {
                unconfirmed += 1
                for _ in 0..<12 {
                    try? await Task.sleep(for: second)
                    monitor.reconnect()
                    if await read() == home {
                        current = home
                        state = .idle
                        return
                    }
                }
            } else {
                unreachable += 1
            }
            try? await Task.sleep(for: second * 2)
        }
        state = .failed("Couldn't switch back to \(home.name). Use the monitor's own buttons.")
    }

    private func write(_ input: Input) async -> Bool {
        await withCheckedContinuation { c in monitor.set(.input, to: input.rawValue) { c.resume(returning: $0) } }
    }

    private func read() async -> Input? {
        await withCheckedContinuation { c in
            monitor.readAll([.input]) { c.resume(returning: $0[.input].flatMap { Input(rawValue: $0.current & 0xFF) }) }
        }
    }
}
