//
//  LidWake — menu bar ovládanie pre /usr/local/bin/lidwake
//
//  Appka beží ako používateľ a volá CLI cez sudo. Heslo nepýta, lebo
//  install.sh pridal NOPASSWD pravidlo scopované na /usr/local/bin/lidwake.
//  Stav číta priamo z /var/run/lidwake.state (644), teplotu cez
//  ProcessInfo.thermalState — obe bez spúšťania subprocesu.
//
//  Kým je session aktívna, appka drží IOPMAssertion
//  PreventUserIdleDisplaySleep — obrazovka nezhasne ani nenaskočí šetrič.
//  Platí aj pre session zapnuté z terminálu, lebo stav sa číta každú sekundu.
//

import AppKit
import IOKit.pwr_mgt

struct LidState {
    let expiry: Date
    var remaining: Int { max(0, Int(expiry.timeIntervalSinceNow)) }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private var statusItem: NSStatusItem!
    private var timer: Timer?

    private let statePath = "/var/run/lidwake.state"
    private let cliPath   = "/usr/local/bin/lidwake"

    /// Assertion, ktorá drží obrazovku zapnutú; 0 = žiadna.
    private var displayAssertion: IOPMAssertionID = 0

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        setDisplayAwake(false)
    }

    // MARK: - Obrazovka

    private func setDisplayAwake(_ on: Bool) {
        if on, displayAssertion == 0 {
            var id: IOPMAssertionID = 0
            let r = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "LidWake: session aktívna, obrazovka nezhasne" as CFString,
                &id)
            if r == kIOReturnSuccess { displayAssertion = id }
        } else if !on, displayAssertion != 0 {
            IOPMAssertionRelease(displayAssertion)
            displayAssertion = 0
        }
    }

    // MARK: - Stav

    private func readState() -> LidState? {
        guard let text = try? String(contentsOfFile: statePath, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2, parts[0] == "expiry",
                  let e = TimeInterval(parts[1]) else { continue }
            return LidState(expiry: Date(timeIntervalSince1970: e))
        }
        return nil
    }

    /// Prehrieva sa natoľko, že to watchdog čoskoro vypne?
    private var thermalIsHot: Bool {
        let s = ProcessInfo.processInfo.thermalState
        return s == .serious || s == .critical
    }

    private var thermalLabel: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:  return "🌡 Teplota: v norme"
        case .fair:     return "🌡 Teplota: mierne zvýšená"
        case .serious:  return "⚠️ Teplota: vysoká — ak potrvá, vypne sa to"
        case .critical: return "🔥 Teplota: kritická — vypína sa"
        @unknown default: return "🌡 Teplota: neznáma"
        }
    }

    private func refresh() {
        guard let button = statusItem.button else { return }
        let state = readState()
        setDisplayAwake((state?.remaining ?? 0) > 0)
        if let s = state, s.remaining > 0 {
            let h = s.remaining / 3600
            let m = (s.remaining % 3600) / 60
            let time = h > 0 ? String(format: "%d:%02d", h, m)
                             : String(format: "%dm", max(1, m))
            button.title = thermalIsHot ? "⚠️ \(time)" : "☕ \(time)"
            button.toolTip = "Neuspí sa a obrazovka nezhasne do \(Self.hhmm.string(from: s.expiry))"
        } else {
            button.title = "💤"
            button.toolTip = "Uspávanie je normálne aktívne"
        }
    }

    private static let hhmm: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()

    // MARK: - Menu

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        let state = readState()
        let active = (state?.remaining ?? 0) > 0

        addDisabled(headerText(state), to: menu)
        addDisabled(thermalLabel, to: menu)
        menu.addItem(.separator())

        for (label, arg) in [("30 minút", "30m"), ("1 hodina", "1h"),
                             ("2 hodiny", "2h"), ("4 hodiny", "4h"), ("8 hodín", "8h")] {
            let item = NSMenuItem(title: label, action: #selector(startPreset(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = arg
            menu.addItem(item)
        }

        let custom = NSMenuItem(title: "Vlastný čas…", action: #selector(promptCustom), keyEquivalent: "")
        custom.target = self
        menu.addItem(custom)

        let until = NSMenuItem(title: "Do času…", action: #selector(promptUntil), keyEquivalent: "")
        until.target = self
        menu.addItem(until)

        menu.addItem(.separator())

        let off = NSMenuItem(title: "Vypnúť teraz", action: #selector(stopNow), keyEquivalent: "")
        off.target = self
        off.isEnabled = active
        menu.addItem(off)

        menu.addItem(.separator())

        let log = NSMenuItem(title: "Otvoriť log", action: #selector(openLog), keyEquivalent: "")
        log.target = self
        menu.addItem(log)

        let quit = NSMenuItem(title: "Ukončiť LidWake", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func addDisabled(_ title: String, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func headerText(_ state: LidState?) -> String {
        guard let s = state, s.remaining > 0 else {
            return "💤 Uspávanie je normálne aktívne"
        }
        let h = s.remaining / 3600, m = (s.remaining % 3600) / 60
        let rem = h > 0 ? "\(h) h \(m) min" : "\(m) min"
        return "☕ Ostáva \(rem) — do \(Self.hhmm.string(from: s.expiry))"
    }

    // MARK: - Akcie

    @objc private func startPreset(_ sender: NSMenuItem) {
        guard let arg = sender.representedObject as? String else { return }
        run([arg])
    }

    @objc private func promptCustom() {
        guard let value = ask(title: "Ako dlho držať notebook hore?",
                              info: "Napríklad: 2h, 90m, 45, 1h30m",
                              placeholder: "2h") else { return }
        run([value])
    }

    @objc private func promptUntil() {
        guard let value = ask(title: "Do kedy držať notebook hore?",
                              info: "Zadaj čas vo formáte HH:MM, napríklad 23:00.\nAk je čas už za nami, myslí sa zajtra.",
                              placeholder: "23:00") else { return }
        run(["until", value])
    }

    @objc private func stopNow() { run(["off"]) }

    @objc private func openLog() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/var/log/lidwake.log"))
    }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: - Volanie CLI

    private func run(_ args: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n", cliPath] + args

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
        } catch {
            alert("Nepodarilo sa spustiť lidwake", error.localizedDescription)
            return
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if process.terminationStatus != 0 {
            alert("lidwake sa nepodaril", output.isEmpty ? "Neznáma chyba." : output)
        }
        refresh()
    }

    // MARK: - UI helpery

    private func ask(title: String, info: String, placeholder: String) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = info
        alert.addButton(withTitle: "Zapnúť")
        alert.addButton(withTitle: "Zrušiť")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = placeholder
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let value = field.stringValue.trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    private func alert(_ title: String, _ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = title
        a.informativeText = message
        a.addButton(withTitle: "OK")
        a.runModal()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
