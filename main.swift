import Cocoa
import Carbon.HIToolbox

// Ctrl+Option+Cmd+C: open a new Terminal tab and run `claude`.
let script = """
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

func openTab() {
    var error: NSDictionary?
    NSAppleScript(source: script)?.executeAndReturnError(&error)
    guard let error = error else { return }
    NSLog("Claude Tab: %@", error)
    NSApp.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = "Claude Tab could not open a tab"
    alert.informativeText = (error[NSAppleScript.errorMessage] as? String ?? "Unknown error")
        + "\n\nCheck System Settings > Privacy & Security > Accessibility and Automation."
    alert.runModal()
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

// Ask for Accessibility access up front (needed to click Terminal's menu).
_ = AXIsProcessTrustedWithOptions(
    [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)

var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                         eventKind: UInt32(kEventHotKeyPressed))
InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
    DispatchQueue.main.async { openTab() }
    return noErr
}, 1, &spec, nil, nil)

var hotKey: EventHotKeyRef?
let status = RegisterEventHotKey(
    UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey | cmdKey),
    EventHotKeyID(signature: OSType(0x434C5442), id: 1),
    GetApplicationEventTarget(), 0, &hotKey)
if status != noErr {
    NSLog("Claude Tab: could not register hotkey (%d)", status)
    exit(1)
}
app.run()
