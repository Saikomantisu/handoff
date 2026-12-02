import AppKit
import ServiceManagement

/// Starts Handoff at login. Registered once, so turning it off in Login Items sticks.
func registerLoginItemOnFirstLaunch() {
    let key = "registeredLoginItem"
    guard !UserDefaults.standard.bool(forKey: key) else { return }
    do {
        try SMAppService.mainApp.register()
        UserDefaults.standard.set(true, forKey: key)
    } catch {
        NSLog("Handoff: could not register login item: \(error)")
    }
}

/// Whether macOS still owns ⌘⇧4: symbolic hotkey 30 is "Save picture of selected area as a file".
/// It has no entry until the user changes it, and then it is on by default.
func systemOwnsAreaShortcut() -> Bool {
    let hotkeys = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString,
                                            "com.apple.symbolichotkeys" as CFString) as? [String: Any]
    let entry = hotkeys?["30"] as? [String: Any]
    return (entry?["enabled"] as? Bool) ?? true
}

func explainShortcutSetup() {
    NSApp.activate()
    let alert = NSAlert()
    alert.messageText = "Turn off the macOS ⌘⇧4 shortcut"
    alert.informativeText = """
        Handoff uses ⌘⇧4, but macOS still owns it. In System Settings, go to \
        Keyboard → Keyboard Shortcuts → Screenshots and turn off \
        “Save picture of selected area as a file”. ⌘⇧3 and ⌘⇧5 keep working.
        """
    alert.addButton(withTitle: "Open Keyboard Settings")
    alert.addButton(withTitle: "Later")
    if alert.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }
}

func openScreenRecordingSettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
}
