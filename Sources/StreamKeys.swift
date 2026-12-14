import AppKit

// Send X87 Ctrl shortcuts straight to the active Moonlight client before
// macOS can claim them as global hotkeys. SDL uses the real modifier events.
// No input is sent to a background application or a different keyboard.
struct StreamKeys {
    private var owner: pid_t?
    private(set) var held = Set<Int>()
    mutating func route(_ e: CGEvent, _ type: CGEventType, _ key: Int, _ app: Context, _ pid: pid_t) -> Bool {
        if owner != pid { held.removeAll(); owner = nil }
        guard app.id == "com.moonlight-stream.moonlight" else { return false }
        if type == .keyDown {
            if e.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
                guard held.contains(key), e.flags.contains(ctrl) else { return held.contains(key) }
            } else {
                held.remove(key)
                guard e.flags.contains(ctrl) else { return false }
            }
            owner = pid
            held.insert(key)
        } else if type == .keyUp {
            guard held.remove(key) != nil else { return false }
        } else { return false }
        // Keep the original scancode and sided modifier flags, including
        // right Ctrl, Ctrl+Shift and Moonlight's Ctrl+Alt+Shift shortcuts.
        e.postToPid(pid)
        return true
    }
}
