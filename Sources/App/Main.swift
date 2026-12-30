import AppKit
import DDC
import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        switch args.first {
        case "get", "set", "power": CommandLineTool.run(args)
        case "snapshot" where args.count >= 2: Snapshot.run(to: args[1], options: Set(args.dropFirst(2)))
        default: MonitorControlsApp.main()
        }
    }
}

struct MonitorControlsApp: App {
    @StateObject private var model: Model

    init() {
        let model = Model()
        _model = StateObject(wrappedValue: model)
        model.start()
    }

    var body: some Scene {
        MenuBarExtra("Monitor Controls", systemImage: "display") {
            Panel(model: model).onAppear { model.refresh() }
        }
        .menuBarExtraStyle(.window)
    }
}

/// `MonitorControls get` prints every setting; `MonitorControls set brightness 40` changes one.
enum CommandLineTool {
    private static let adjustable: [Setting] = [.brightness, .contrast, .volume]

    static func run(_ args: [String]) {
        let monitor = Monitor()
        if args == ["get"] {
            monitor.readAll(Setting.allCases) { found in
                for s in Setting.allCases { print(s.name, found[s].map { "\($0.current)/\($0.max)" } ?? "no answer") }
                exit(found.isEmpty ? 1 : 0)
            }
        } else if args == ["power", "on"] || args == ["power", "off"] {
            monitor.set(.power, to: args[1] == "on" ? Power.on : Power.standby) { exit($0 ? 0 : 1) }
        } else if args.count == 3, let s = Setting(name: args[1]), adjustable.contains(s), let v = Int(args[2]), 0...100 ~= v {
            monitor.set(s, to: v) { exit($0 ? 0 : 1) }
        } else {
            print("Usage: get | power <on|off> | set <\(adjustable.map(\.name).joined(separator: "|"))> <0-100>")
            exit(2)
        }
        dispatchMain()
    }
}

/// Draws the panel to a PNG without opening it on screen, to check the layout.
/// Uses a stand-in monitor. Options: light, off, naming.
@MainActor enum Snapshot {
    private struct Stand: MonitorLink {
        let power: Int
        func reconnect() {}
        func readAll(_ settings: [Setting], done: @escaping @Sendable ([Setting: Reading]) -> Void) {
            let all: [Setting: Int] = [.brightness: 100, .contrast: 67, .volume: 50, .input: 15, .power: power]
            done(all.mapValues { Reading(current: $0, max: 100) })
        }
        func set(_ setting: Setting, to value: Int, done: @escaping @Sendable (Bool) -> Void) { done(true) }
    }

    static func run(to path: String, options: Set<String>) {
        let app = NSApplication.shared
        app.appearance = NSAppearance(named: options.contains("light") ? .aqua : .darkAqua)
        let model = Model(monitor: Stand(power: options.contains("off") ? 2 : 1))
        model.refresh()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let panel = Panel(model: model, naming: options.contains("naming"))
        let view = NSHostingView(rootView: panel
            .environment(\.controlActiveState, .key)
            .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 16, style: .continuous)))
        view.frame.size = view.fittingSize
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = view
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
        view.cacheDisplay(in: view.bounds, to: rep)
        do { try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) } catch { exit(1) }
        print("panel size", view.frame.size)
        exit(0)
    }
}
