// Tab Hotkey for Claude Code: Ctrl+Option+Cmd+C opens a new Terminal tab and runs `claude`.
// Not affiliated with or endorsed by Anthropic.
import Cocoa
import Carbon.HIToolbox
import ServiceManagement

let appName = "Tab Hotkey for Claude Code"
let shortcutName = "Control + Option + Command + C"
let bundleID = "com.sidharthbhatia.tab-hotkey"
let terminalID = "com.apple.Terminal"
let eventsID = "com.apple.systemevents"

let openTabScript = """
if application "Terminal" is not running then
    tell application "Terminal"
        activate
        delay 1
        if (count windows) is 0 then
            do script "claude"
        else
            do script "claude" in window 1
        end if
    end tell
    return
end if
tell application "Terminal"
    activate
    if (count (windows whose visible is true)) is 0 then
        do script "claude"
        return
    end if
    set oldTTY to tty of selected tab of front window
end tell
tell application "System Events" to tell process "Terminal"
    click menu item 1 of menu 1 of menu item "New Tab" of menu 1 of menu bar item "Shell" of menu bar 1
end tell
tell application "Terminal"
    repeat 30 times
        delay 0.1
        if tty of selected tab of front window is not oldTTY then
            do script "claude" in selected tab of front window
            return
        end if
    end repeat
end tell
error "The new tab did not open."
"""

func openSettings(_ pane: String) {
    let url = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
    NSWorkspace.shared.open(URL(string: url)!)
}

/// Is `claude` known to the user's shell? Runs an interactive login shell, so call off the main thread.
func claudeIsInstalled() -> Bool {
    let task = Process()
    let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
    task.executableURL = URL(fileURLWithPath: shell)
    task.arguments = ["-ilc", "command -v claude"]
    task.standardInput = FileHandle.nullDevice
    task.standardOutput = FileHandle.nullDevice
    task.standardError = FileHandle.nullDevice
    let done = DispatchSemaphore(value: 0)
    task.terminationHandler = { _ in done.signal() }
    do { try task.run() } catch { return false }
    if done.wait(timeout: .now() + 10) == .timedOut {
        kill(task.processIdentifier, SIGKILL)
        return false
    }
    return task.terminationStatus == 0
}

/// Whether we may send Apple events to an app. The target has to be running for a real answer.
func automationStatus(_ target: String, ask: Bool) -> OSStatus {
    let descriptor = NSAppleEventDescriptor(bundleIdentifier: target)
    guard let desc = descriptor.aeDesc else { return OSStatus(procNotFound) }
    return AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, ask)
}

func launchQuietly(_ id: String, then: @escaping () -> Void) {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return then() }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { then() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    var window: NSWindow?
    var timer: Timer?
    var hotKeyOK = false
    var claudeFound: Bool?
    // Remembered, because macOS gives no answer while Terminal or System Events is not running.
    var automationAllowed = UserDefaults.standard.bool(forKey: "automationAllowed") {
        didSet { UserDefaults.standard.set(automationAllowed, forKey: "automationAllowed") }
    }

    let accessibilityLabel = NSTextField(wrappingLabelWithString: "")
    let automationLabel = NSTextField(wrappingLabelWithString: "")
    let claudeLabel = NSTextField(wrappingLabelWithString: "")
    let hotKeyLabel = NSTextField(wrappingLabelWithString: "")
    let loginBox = NSButton(checkboxWithTitle: "Start at login", target: nil, action: nil)

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        hotKeyOK = registerHotKey()

        let defaults = UserDefaults.standard
        let firstRun = !defaults.bool(forKey: "didSetup")
        if firstRun {
            try? SMAppService.mainApp.register()
            defaults.set(true, forKey: "didSetup")
        }
        if firstRun || !AXIsProcessTrusted() || !hotKeyOK { showSetup() }
    }

    // Opening the app again (Finder, Spotlight) brings up the setup window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSetup()
        return false
    }

    // MARK: Hotkey

    func registerHotKey() -> Bool {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.openTab() }
            return noErr
        }, 1, &spec, nil, nil)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey | cmdKey),
            EventHotKeyID(signature: OSType(0x54484B59), id: 1),
            GetApplicationEventTarget(), 0, &ref)
        if status != noErr { NSLog("Could not register hotkey (%d)", status) }
        return status == noErr
    }

    @objc func openTab() {
        var error: NSDictionary?
        NSAppleScript(source: openTabScript)?.executeAndReturnError(&error)
        guard let error = error else { return }
        NSLog("Could not open a tab: %@", error)
        let alert = NSAlert()
        alert.messageText = "Could not open a new tab"
        alert.informativeText = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
        alert.addButton(withTitle: "Check Setup")
        alert.addButton(withTitle: "Close")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { showSetup() }
    }

    // MARK: Menu bar

    func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "terminal", accessibilityDescription: appName)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, on: Bool = false) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = on ? .on : .off
            menu.addItem(item)
        }
        add("New Claude Code Tab  (⌃⌥⌘C)", #selector(openTab))
        menu.addItem(.separator())
        add("Setup…", #selector(showSetup))
        add("Start at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        add("Uninstall…", #selector(uninstall))
        menu.addItem(.separator())
        add("Quit", #selector(quit))
    }

    @objc func quit() { NSApp.terminate(nil) }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            NSLog("Login item: %@", error.localizedDescription)
            SMAppService.openSystemSettingsLoginItems()
        }
        refresh()
    }

    @objc func uninstall() {
        let alert = NSAlert()
        alert.messageText = "Uninstall \(appName)?"
        alert.informativeText = "This removes the login item and its permissions, and moves the app to the Trash. Claude Code itself is not touched."
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        try? SMAppService.mainApp.unregister()
        for service in ["Accessibility", "AppleEvents"] {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            task.arguments = ["reset", service, bundleID]
            try? task.run()
            task.waitUntilExit()
        }
        UserDefaults.standard.removePersistentDomain(forName: bundleID)
        NSWorkspace.shared.recycle([Bundle.main.bundleURL]) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: Setup window

    @objc func showSetup() {
        if window == nil { buildWindow() }
        refresh()
        checkClaude()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self = self, self.window?.isVisible == true else { return t.invalidate() }
            self.refresh()
        }
    }

    func buildWindow() {
        func button(_ title: String, _ action: Selector) -> NSButton {
            NSButton(title: title, target: self, action: action)
        }
        let intro = NSTextField(wrappingLabelWithString:
            "Press \(shortcutName) in any app to open a new Terminal tab running Claude Code. Finish the steps below once.")
        loginBox.target = self
        loginBox.action = #selector(toggleLogin)
        let footer = NSTextField(wrappingLabelWithString:
            "Then close this window and try the shortcut. The app stays in the menu bar. Not affiliated with Anthropic.")
        footer.textColor = .secondaryLabelColor

        let views: [NSView] = [
            intro,
            accessibilityLabel, button("Open Accessibility Settings", #selector(askAccessibility)),
            automationLabel, button("Allow Terminal Control", #selector(askAutomation)),
            claudeLabel, button("Check Again", #selector(checkClaude)),
            hotKeyLabel, loginBox, footer,
        ]
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        for index in [0, 2, 4, 6, 8] { stack.setCustomSpacing(18, after: views[index]) }
        stack.translatesAutoresizingMaskIntoConstraints = false
        for case let label as NSTextField in views {
            label.preferredMaxLayoutWidth = 420
            label.widthAnchor.constraint(equalToConstant: 420).isActive = true
        }

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 400),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = appName
        w.isReleasedWhenClosed = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.widthAnchor.constraint(equalToConstant: 460),
        ])
        w.contentView = content
        w.setContentSize(content.fittingSize)
        w.center()
        window = w
    }

    func refresh() {
        func mark(_ ok: Bool) -> String { ok ? "✅" : "⬜️" }
        let trusted = AXIsProcessTrusted()
        accessibilityLabel.stringValue = "\(mark(trusted)) 1. Accessibility: turn on \(appName)."
        automationLabel.stringValue = "\(mark(automationAllowed)) 2. Automation: click the button, then click Allow for Terminal and System Events."
        switch claudeFound {
        case nil: claudeLabel.stringValue = "⏳ 3. Looking for Claude Code…"
        case true?: claudeLabel.stringValue = "✅ 3. Claude Code is installed."
        case false?: claudeLabel.stringValue = "⚠️ 3. The \"claude\" command was not found. Install Claude Code (claude.com/claude-code), then check again."
        }
        hotKeyLabel.stringValue = hotKeyOK
            ? "✅ Shortcut ready: \(shortcutName)"
            : "⚠️ Another app is using \(shortcutName). Quit it, then reopen this app."
        loginBox.state = SMAppService.mainApp.status == .enabled ? .on : .off
        window?.contentView.map { window?.setContentSize($0.fittingSize) }
    }

    @objc func askAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openSettings("Privacy_Accessibility")
    }

    @objc func askAutomation() {
        launchQuietly(terminalID) {
            launchQuietly(eventsID) {
                let results = [terminalID, eventsID].map { automationStatus($0, ask: true) }
                DispatchQueue.main.async {
                    self.automationAllowed = results.allSatisfy { $0 == noErr }
                    self.refresh()
                    // A previous "Don't Allow" is not asked again; send the user to Settings.
                    if results.contains(OSStatus(errAEEventNotPermitted)) { openSettings("Privacy_Automation") }
                }
            }
        }
    }

    @objc func checkClaude() {
        claudeFound = nil
        refresh()
        // Refresh the Automation tick too, without prompting.
        let results = [terminalID, eventsID].map { automationStatus($0, ask: false) }
        if results.allSatisfy({ $0 == noErr }) {
            automationAllowed = true
        } else if results.contains(where: { $0 != noErr && $0 != OSStatus(procNotFound) }) {
            automationAllowed = false
        }
        DispatchQueue.global().async {
            let found = claudeIsInstalled()
            DispatchQueue.main.async {
                self.claudeFound = found
                self.refresh()
            }
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
