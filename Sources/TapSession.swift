import Foundation

// Keep recovery independent from app launch and from the user's pause setting.
final class TapSession {
    private(set) var active = false

    @discardableResult
    func reconcile(trusted: Bool, listening: Bool, paused: Bool,
                            stop: () -> Void, install: () -> Bool, start: () -> Void) -> Bool {
        if active && trusted && listening { return false }
        let wasActive = active
        if active {
            active = false
            stop()
        }
        if trusted && install() {
            active = true
            if !paused { start() }
        }
        return wasActive || active
    }
}
