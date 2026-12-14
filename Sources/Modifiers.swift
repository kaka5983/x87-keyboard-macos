import AppKit
import IOKit

// The X87 reports the physical Alt keys as GUI and the Win keys as Alt.
// The service-local mapping disappears when the Bluetooth device disconnects.
final class Modifiers {
    enum State: String { case absent, empty, mapped, stream, capsOnly, other, error }
    var correctAlt: Bool { !UserDefaults.standard.bool(forKey:"nativeOrder") }
    private let src = "HIDKeyboardModifierMappingSrc", dst = "HIDKeyboardModifierMappingDst"
    private var pairs: [[String:UInt64]] {
        [0xe2,0xe3,0xe6,0xe7].map { (usage:UInt64) in
            [src:0x700000000 + usage,dst:0x700000000 + (usage ^ 1)]
        }
    }
    // Only this keyboard in local apps: route Caps Lock through unused F18
    // before macOS sees a language-switch request. Keep native Caps in streams.
    private var capsPair: [[String:UInt64]] { [[src:0x700000039, dst:0x70000006d]] }
    private func property(_ args: [String]) -> String? {
        guard let match = X87.matcher else { return nil }
        let task = Process(), output = Pipe()
        task.executableURL = URL(fileURLWithPath:"/usr/bin/hidutil")
        task.arguments = ["property","--matching",match] + args
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return task.terminationStatus == 0 ? String(data:data,encoding:.utf8) : nil
    }
    func state() -> State {
        guard X87.location != nil else { return .absent }
        guard let text = property(["--get","UserKeyMapping"]) else { return .error }
        let parts = text.components(separatedBy:"UserKeyMapping")
        guard parts.count == 2 else { return parts.count == 1 ? .absent : .other }
        let value = parts[1].trimmingCharacters(in:.whitespacesAndNewlines)
        if value == "(null)" { return .empty }
        guard let entries = try? PropertyListSerialization.propertyList(from:Data(value.utf8),format:nil)
                as? [[String:String]] else { return .other }
        if entries.isEmpty { return .empty }
        func matches(_ mapping: [[String:UInt64]]) -> Bool {
            let expected = mapping.map { $0.mapValues { String($0) } }
            return entries.count == expected.count && expected.allSatisfy(entries.contains)
        }
        if matches(pairs + capsPair) { return .mapped }
        if matches(capsPair) { return .capsOnly }
        return matches(pairs) ? .stream : .other
    }
    @discardableResult func set(_ enable: Bool, remote: Bool = false) -> State {
        let existing = state()
        // Never clear or replace someone else's remapping.
        let swap = correctAlt
        let target: State = !enable ? .empty : remote ? (swap ? .stream : .empty) : (swap ? .mapped : .capsOnly)
        guard existing != target, [.mapped,.stream,.capsOnly,.empty].contains(existing) else { return existing }
        if existing == .mapped || existing == .capsOnly { indicator(false) }
        let entries = enable ? (swap ? pairs : []) + (remote ? [] : capsPair) : []
        guard let data = try? JSONSerialization.data(withJSONObject:["UserKeyMapping":entries]),
              property(["--set",String(decoding:data,as:UTF8.self)]) != nil else { return .error }
        return state()
    }

    private var port: IONotificationPortRef?
    private var iterator: io_iterator_t = 0
    private let queue = DispatchQueue(label:"local.x87.keyboard.modifiers")
    private var enabled = false
    private var streaming = false
    private var locked = false
    private var work: DispatchWorkItem?
    var changed: ((State) -> Void)?
    private func indicator(_ on: Bool) {
        _ = property(["--set","{\"HIDCapsLockState\":\(on)}"])
    }
    func capsChanged(_ on: Bool) {
        locked = on
        guard enabled, !streaming else { return }
        queue.async { [weak self] in
            guard let self = self, [.mapped,.capsOnly].contains(self.state()) else { return }
            self.indicator(on)
        }
    }
    func foreground(_ remote: Bool) {
        guard remote != streaming else { return }
        streaming = remote
        refresh()
    }
    func start() {
        enabled = true
        if port == nil, let p = IONotificationPortCreate(kIOMainPortDefault) {
            port = p
            IONotificationPortSetDispatchQueue(p,.main)
            if IOServiceAddMatchingNotification(p,kIOFirstMatchNotification,
                IOServiceMatching("IOHIDEventService"), { ref, iterator in
                    guard let ref = ref else { return }
                    Unmanaged<Modifiers>.fromOpaque(ref).takeUnretainedValue().drain(iterator)
                },Unmanaged.passUnretained(self).toOpaque(),&iterator) == KERN_SUCCESS {
                drain(iterator)
            }
        }
        refresh()
    }
    private func drain(_ services: io_iterator_t) {
        while true {
            let service = IOIteratorNext(services)
            guard service != 0 else { return }
            defer { IOObjectRelease(service) }
            if X87.candidate(service) != nil { refresh(after:0.35) }
        }
    }
    func refresh(after delay: Double = 0.0, retry: Bool = true) {
        guard enabled else { return }
        work?.cancel()
        if X87.location == nil { X87.bindIfUnique() }
        if X87.location == nil { changed?(.absent); return }
        let remote = streaming, light = locked
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            let result = self.set(true,remote:remote)
            if result == .mapped || result == .capsOnly { self.indicator(light) }
            DispatchQueue.main.async {
                guard self.enabled, self.streaming == remote else { return }
                self.changed?(result)
                if retry && (result == .absent || result == .error || (result == .empty && !remote)) {
                    self.refresh(after:1.5,retry:false)
                }
            }
        }
        work = item
        queue.asyncAfter(deadline:.now()+delay,execute:item)
    }
    func stop() {
        guard enabled else { return }
        enabled = false
        locked = false
        work?.cancel()
        queue.sync { _ = self.set(false) }
    }
    deinit {
        if iterator != 0 { IOObjectRelease(iterator) }
        if let p = port { IONotificationPortDestroy(p) }
    }
}
