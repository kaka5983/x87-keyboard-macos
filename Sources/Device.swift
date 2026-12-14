import AppKit
import IOKit.hid

// VID/PID 0:0 is shared with some built-in keyboards. Require an exact
// product, transport, usage and a locally selected location for every edit.
enum X87 {
    static let product = "X87 V2 BT1"
    static let transport = "Bluetooth Low Energy"
    private static let preference = "boundLocation"
    static var location: Int? {
        let value = UserDefaults.standard.integer(forKey:preference)
        return value > 0 && value <= Int(UInt32.max) ? value : nil
    }
    static var matcher: String? {
        guard let id = location else { return nil }
        return """
        {"Product":"\(product)","LocationID":\(id),"PrimaryUsagePage":1,"PrimaryUsage":6,"Transport":"\(transport)"}
        """
    }
    private static let process = dlopen(nil, RTLD_LAZY)
    private typealias CopyHID = @convention(c) (CGEvent) -> Unmanaged<CFTypeRef>?
    private typealias GetID = @convention(c) (CFTypeRef) -> UInt64
    private static let copyHID = dlsym(process, "CGEventCopyIOHIDEvent").map { unsafeBitCast($0, to: CopyHID.self) }
    private static let getID = dlsym(process, "IOHIDEventGetSenderID").map { unsafeBitCast($0, to: GetID.self) }
    static var supported: Bool { copyHID != nil && getID != nil }
    private static var known: [UInt64: Bool] = [:]
    static func forgetSenders() { known.removeAll() }

    static func candidate(_ service: io_service_t) -> Int? {
        func get(_ key: String) -> AnyObject? {
            IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue()
        }
        guard get("Product") as? String == product, get("Transport") as? String == transport,
              get("PrimaryUsagePage") as? Int == 1, get("PrimaryUsage") as? Int == 6,
              get("Built-In") as? Bool != true,
              let id = get("LocationID") as? Int, id > 0, id <= Int(UInt32.max) else { return nil }
        return id
    }

    static func select(from locations: [Int], saved: Int?) -> Int? {
        let selection = locations.filter { $0 > 0 && (saved == nil || $0 == saved) }
        return selection.count == 1 ? selection[0] : nil
    }

    @discardableResult static func bindIfUnique(replacing: Bool = false) -> Bool {
        let saved = replacing ? nil : location
        guard let id = select(from:candidates(),saved:saved) else { return false }
        if id != location {
            known.removeAll()
            UserDefaults.standard.set(id,forKey:preference)
        }
        return true
    }

    static func accepts(_ id: UInt64) -> Bool {
        guard id != 0, let bound = location else { return false }
        if let result = known[id] { return result }
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(id))
        guard s != 0 else { return false }
        defer { IOObjectRelease(s) }
        let result = candidate(s) == bound
        if known.count >= 48 { known.removeAll() }
        known[id] = result
        return result
    }

    static func accepts(_ event: CGEvent) -> Bool {
        guard let hid = copyHID?(event)?.takeRetainedValue(), let read = getID else { return false }
        return accepts(read(hid))
    }

    static func candidates() -> [Int] { devices().map(\.location) }

    static func registryID(_ service: io_service_t) -> UInt64? {
        var id: UInt64 = 0
        guard IORegistryEntryGetRegistryEntryID(service,&id) == KERN_SUCCESS, id != 0 else { return nil }
        return id
    }

    static func devices() -> [(location: Int, registryID: UInt64)] {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDEventService"), &iter) == 0
            else { return [] }
        defer { IOObjectRelease(iter) }
        var list: [(location: Int, registryID: UInt64)] = []
        while true {
            let s = IOIteratorNext(iter)
            if s == 0 { return list }
            defer { IOObjectRelease(s) }
            if let location = candidate(s), let id = registryID(s) { list.append((location,id)) }
        }
    }
}
