import Carbon.HIToolbox
import Foundation

/// Runs the system screenshot tool interactively, which gives the native crosshair,
/// Space for window capture and Esc to cancel. A cancelled capture writes no file.
func captureInteractively(to url: URL) async {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/sbin/screencapture")
    process.arguments = ["-i", "-t", "png", url.path] // PNG even if the user set another screenshot format
    await withCheckedContinuation { continuation in
        process.terminationHandler = { _ in continuation.resume() }
        do {
            try process.run()
        } catch {
            NSLog("Handoff: screencapture failed to start: \(error)")
            continuation.resume()
        }
    }
}

/// ⌘⇧4 as a global hotkey through Carbon, which needs no Accessibility permission.
enum Hotkey {
    private static var action: () -> Void = {}
    private static var ref: EventHotKeyRef?

    static func register(_ action: @escaping () -> Void) {
        Self.action = action
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { Hotkey.action() }
            return noErr
        }, 1, &pressed, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x4844_4F46), id: 1) // "HDOF"
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_4), UInt32(cmdKey | shiftKey), id,
                                         GetApplicationEventTarget(), 0, &ref)
        if status != noErr { NSLog("Handoff: could not register ⌘⇧4 (\(status))") }
    }
}
