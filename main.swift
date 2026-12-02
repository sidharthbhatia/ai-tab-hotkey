// AI Tab Hotkey: Ctrl+Option+Cmd+C opens a new Terminal tab running Claude Code or GitHub Copilot CLI.
// Not affiliated with or endorsed by Anthropic or GitHub.
import Cocoa
import Carbon.HIToolbox
import ServiceManagement

let appName = "AI Tab Hotkey"
let shortcutName = "Control + Option + Command + C"
let bundleID = "com.sidharthbhatia.ai-tab-hotkey"
let terminalID = "com.apple.Terminal"
let eventsID = "com.apple.systemevents"

/// The CLIs this app can open. The raw value is the shell command.
enum Tool: String, CaseIterable {
    case claude, copilot
    var title: String { self == .claude ? "Claude Code" : "GitHub Copilot CLI" }
    var installerURL: String { self == .claude ? "https://claude.ai/install.sh" : "https://gh.io/copilot-install" }
}

enum ToolState { case ready, offPath, missing }

func shellQuoted(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func appleScriptString(_ text: String) -> String {
    "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
}

/// AppleScript that runs `command` in a new Terminal tab (or window if there is none).
func openTabScript(_ command: String) -> String {
    let run = "do script " + appleScriptString(command)
    return """
if application "Terminal" is not running then
    tell application "Terminal"
        activate
        delay 1
        if (count windows) is 0 then
            \(run)
        else
            \(run) in window 1
        end if
    end tell
    return
end if
tell application "Terminal"
    activate
    if (count (windows whose visible is true)) is 0 then
        \(run)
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
            \(run) in selected tab of front window
            return
        end if
    end repeat
end tell
error "The new tab did not open."
"""
}

func openSettings(_ pane: String) {
    let url = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
    NSWorkspace.shared.open(URL(string: url)!)
}

/// Is the command known to the user's shell? Runs an interactive login shell, so call off the main thread.
func shellFinds(_ command: String) -> Bool {
    let task = Process()
    let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
    task.executableURL = URL(fileURLWithPath: shell)
    task.arguments = ["-ilc", "command -v \(command)"]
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

func state(of tool: Tool) -> ToolState {
    if shellFinds(tool.rawValue) { return .ready }
    let local = NSHomeDirectory() + "/.local/bin/" + tool.rawValue
    return FileManager.default.isExecutableFile(atPath: local) ? .offPath : .missing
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

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    var statusItem: NSStatusItem!
    var window: NSWindow?
    var timer: Timer?
    var hotKeyOK = false
    var states: [Tool: ToolState] = [:]
    var checking = false

    var tool: Tool? {
        get { UserDefaults.standard.string(forKey: "tool").flatMap(Tool.init) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: "tool") }
    }
    var folder: String? {
        get { UserDefaults.standard.string(forKey: "folder") }
        set { UserDefaults.standard.set(newValue, forKey: "folder") }
    }
    // Remembered, because macOS gives no answer while Terminal or System Events is not running.
    var automationAllowed = UserDefaults.standard.bool(forKey: "automationAllowed") {
        didSet { UserDefaults.standard.set(automationAllowed, forKey: "automationAllowed") }
    }

    let accessibilityLabel = NSTextField(wrappingLabelWithString: "")
    let automationLabel = NSTextField(wrappingLabelWithString: "")
    let toolLabel = NSTextField(wrappingLabelWithString: "")
    let toolPopup = NSPopUpButton()
    let installButton = NSButton()
    let folderLabel = NSTextField(wrappingLabelWithString: "")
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
        if firstRun || !AXIsProcessTrusted() || !hotKeyOK || tool == nil { showSetup() }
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
        // Nothing chosen yet: let the setup window sort it out.
        guard let tool = tool else { return showSetup() }
        var command = tool.rawValue
        if let folder = folder {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
                return showSetup()
            }
            command = "cd \(shellQuoted(folder)) && \(command)"
        }
        // If this app was started from inside a Claude Code session, its environment carries that
        // session's markers, and Claude Code would then refuse to save transcripts. Start clean.
        command = "unset CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_CHILD_NOTES_DIR CLAUDE_CODE_SESSION_ID CLAUDE_CODE_SESSION_ATTENDED 2>/dev/null; " + command
        var error: NSDictionary?
        NSAppleScript(source: openTabScript(command))?.executeAndReturnError(&error)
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
        add("New \(tool?.title ?? "AI") Tab  (⌃⌥⌘C)", #selector(openTab))
        for each in Tool.allCases where states[each] == .ready || tool == each {
            add("Use \(each.title)", each == .claude ? #selector(useClaude) : #selector(useCopilot), on: tool == each)
        }
        menu.addItem(.separator())
        add("Setup…", #selector(showSetup))
        add("Start at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        add("Uninstall…", #selector(uninstall))
        menu.addItem(.separator())
        add("Quit \(appName)", #selector(quit))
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
        alert.informativeText = "This removes the login item and its permissions, and moves the app to the Trash. Claude Code, Copilot CLI and your shell settings are not touched."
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
        checkSetup()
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
            "Press \(shortcutName) in any app to open a new Terminal tab running Claude Code or GitHub Copilot CLI. Finish the steps below once.")
        toolPopup.target = self
        toolPopup.action = #selector(pickTool)
        installButton.bezelStyle = .rounded
        installButton.target = self
        installButton.action = #selector(installTool)
        loginBox.target = self
        loginBox.action = #selector(toggleLogin)
        let footer = NSTextField(wrappingLabelWithString:
            "Then close this window and try the shortcut. The app stays in the menu bar. Not affiliated with Anthropic or GitHub.")
        footer.textColor = .secondaryLabelColor

        let views: [NSView] = [
            intro,
            accessibilityLabel, button("Open Accessibility Settings", #selector(askAccessibility)),
            automationLabel, button("Allow Terminal Control", #selector(askAutomation)),
            toolLabel, toolPopup, installButton, button("Check Again", #selector(checkSetup)),
            folderLabel, button("Choose Folder…", #selector(chooseFolder)),
            button("Use Terminal's Default", #selector(clearFolder)),
            hotKeyLabel, loginBox, footer,
        ]
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        for index in [0, 2, 4, 8, 11, 13] { stack.setCustomSpacing(18, after: views[index]) }
        stack.translatesAutoresizingMaskIntoConstraints = false
        for case let label as NSTextField in views {
            label.preferredMaxLayoutWidth = 420
            label.widthAnchor.constraint(equalToConstant: 420).isActive = true
        }

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 400),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = appName
        w.isReleasedWhenClosed = false
        w.delegate = self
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
        refreshTool()
        folderLabel.stringValue = "4. Sessions start in: " + (folder.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Terminal's default folder")
        if let folder = folder, !FileManager.default.fileExists(atPath: folder) {
            folderLabel.stringValue += "\n⚠️ That folder no longer exists. Choose another."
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

    func refreshTool() {
        let titles = Tool.allCases.map { each -> String in
            switch states[each] {
            case .ready?: return each.title
            case .offPath?: return each.title + " (not on PATH)"
            case .missing?: return each.title + " (not installed)"
            case nil: return each.title
            }
        }
        let wanted = ["Choose…"] + titles
        if toolPopup.itemTitles != wanted {
            toolPopup.removeAllItems()
            toolPopup.addItems(withTitles: wanted)
        }
        toolPopup.selectItem(at: tool.flatMap { Tool.allCases.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)

        installButton.isHidden = true
        if checking {
            toolLabel.stringValue = "⏳ 3. Looking for Claude Code and Copilot CLI…"
        } else if let tool = tool {
            switch states[tool] {
            case .ready?:
                toolLabel.stringValue = "✅ 3. The shortcut opens \(tool.title)."
            case .offPath?:
                toolLabel.stringValue = "⚠️ 3. \(tool.title) is installed, but Terminal cannot find the \"\(tool.rawValue)\" command."
                installButton.title = "Set Up Command…"
                installButton.isHidden = false
            default:
                toolLabel.stringValue = "⚠️ 3. \(tool.title) is not installed."
                installButton.title = "Install \(tool.title)…"
                installButton.isHidden = false
            }
        } else {
            toolLabel.stringValue = "⬜️ 3. Choose what the shortcut should open."
        }
    }

    @objc func pickTool() {
        let index = toolPopup.indexOfSelectedItem - 1
        tool = Tool.allCases.indices.contains(index) ? Tool.allCases[index] : nil
        refresh()
    }

    @objc func useClaude() { tool = .claude; refresh() }
    @objc func useCopilot() { tool = .copilot; refresh() }

    /// Asks first, then runs setup-cli.sh in a visible Terminal window.
    @objc func installTool() {
        guard let tool = tool,
              let script = Bundle.main.path(forResource: "setup-cli", ofType: "sh") else { return }
        let alert = NSAlert()
        alert.messageText = "Set up the \"\(tool.rawValue)\" command?"
        let install = states[tool] == .missing
            ? "• Download and run the official installer from \(tool.installerURL)\n" : ""
        alert.informativeText = "A Terminal window will:\n" + install
            + "• If Terminal still cannot find the command, add ~/.local/bin to your PATH in your shell settings file (a backup is kept)."
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let command = "/bin/bash \(shellQuoted(script)) \(tool.rawValue)"
        var error: NSDictionary?
        NSAppleScript(source: "tell application \"Terminal\"\nactivate\ndo script \(appleScriptString(command))\nend tell")?
            .executeAndReturnError(&error)
        if let error = error {
            NSLog("Could not start setup: %@", error)
            let failed = NSAlert()
            failed.messageText = "Could not open Terminal"
            failed.informativeText = "Finish step 2 first, then try again."
            failed.runModal()
        }
    }

    @objc func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use This Folder"
        if let folder = folder { panel.directoryURL = URL(fileURLWithPath: folder) }
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folder = url.path
        refresh()
    }

    @objc func clearFolder() { folder = nil; refresh() }

    // Re-check when the user comes back, for example after running the installer.
    func windowDidBecomeKey(_ notification: Notification) { checkSetup() }

    @objc func checkSetup() {
        if checking { return }
        checking = true
        refresh()
        // Refresh the Automation tick too, without prompting.
        let results = [terminalID, eventsID].map { automationStatus($0, ask: false) }
        if results.allSatisfy({ $0 == noErr }) {
            automationAllowed = true
        } else if results.contains(where: { $0 != noErr && $0 != OSStatus(procNotFound) }) {
            automationAllowed = false
        }
        DispatchQueue.global().async {
            let found = Dictionary(uniqueKeysWithValues: Tool.allCases.map { ($0, state(of: $0)) })
            DispatchQueue.main.async {
                self.states = found
                self.checking = false
                // Only one installed: no need to ask.
                let ready = Tool.allCases.filter { found[$0] == .ready }
                if self.tool == nil && ready.count == 1 { self.tool = ready[0] }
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
