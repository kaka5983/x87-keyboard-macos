import AppKit

// Keep physical keys separate from shortcuts. A plain letter can disqualify
// a Shift tap even if the letter had no translation.
struct KeyState {
    private(set) var owner: pid_t?
    private var held = Set<Int>()
    private var abandoned = Set<Int>()
    var actions: [Int:Action] = [:]
    var stream = StreamKeys()
    var canStartShiftTap: Bool { held.isEmpty }

    mutating func focus(_ pid: pid_t?) {
        guard pid != owner else { return }
        // The old application is no longer a valid delivery target. Retire
        // its shortcuts, and consume their remaining repeats/releases here.
        abandoned.formUnion(actions.keys)
        abandoned.formUnion(stream.held)
        actions.removeAll()
        stream = StreamKeys()
        owner = pid
    }

    mutating func consumeTail(_ key: Int, _ type: CGEventType, repeating: Bool) -> Bool {
        if type == .keyUp {
            held.remove(key)
            return abandoned.remove(key) != nil
        }
        if repeating { return abandoned.contains(key) }
        abandoned.remove(key)
        held.insert(key)
        return false
    }
}
