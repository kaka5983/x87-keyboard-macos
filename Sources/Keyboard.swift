import AppKit
import Carbon.HIToolbox

let deviceBits: UInt64 = 0x207f // left/right Ctrl, Alt, Shift and Command
func replacing(_ original: Mods, with dest: Mods) -> Mods {
    var bits = original.rawValue & ~(mainMods.rawValue | deviceBits)
    bits |= dest.rawValue
    for (flag, bit) in [(ctrl,1),(cmd,8),(alt,32),(shift,2)] where dest.contains(flag) {
        bits |= UInt64(bit)
    }
    return Mods(rawValue: bits)
}

func translate(_ e: CGEvent, _ target: Int, _ mods: Mods) -> CGEvent {
    let src = Int(e.getIntegerValueField(.keyboardEventKeycode))
    if src != target, let fresh = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(target),keyDown:e.type == .keyDown) {
        fresh.flags = replacing(fresh.flags.intersection([.maskSecondaryFn,.maskNumericPad])
            .union(e.flags.intersection([.maskAlphaShift])), with:mods)
        fresh.timestamp = e.timestamp
        fresh.setIntegerValueField(.keyboardEventAutorepeat,value:e.getIntegerValueField(.keyboardEventAutorepeat))
        return fresh
    }
    e.flags = replacing(e.flags,with:mods)
    return e
}

// Match physical Alt before translating Ctrl+A to Cmd+A.
func weChatKey(_ key: Int, _ flags: Mods, _ app: Context, _ physicalAlt: Mods) -> Bool {
    !app.remote && !app.id.isEmpty && key == kVK_ANSI_A && flags.intersection(mainMods) == physicalAlt
}

private let letterKeys = [0,11,8,2,14,3,5,4,34,38,40,37,46,45,31,35,12,15,1,17,32,9,13,7,16,6]

struct X87Caps {
    private(set) var on = false
    private var held = false
    mutating func release() { held = false }
    mutating func press(_ type: CGEventType, repeating: Bool) -> Bool {
        if type == .keyUp { held = false; return false }
        guard type == .keyDown, !held, !repeating else { return false }
        held = true
        on.toggle()
        return true
    }
    func apply(_ e: CGEvent, key: Int, app: Context) {
        guard on, !app.remote, e.flags.intersection([ctrl,alt,cmd,.maskSecondaryFn]).isEmpty,
              let index = letterKeys.firstIndex(of:key) else { return }
        let lower = e.flags.contains(shift)
        // Keep the IME in its current mode. macOS otherwise capitalizes
        // Shift+Caps as well; Windows uses it for a temporary lowercase.
        e.flags = replacing(e.flags,with:[]).union(.maskAlphaShift)
        var letter = UniChar((lower ? 97 : 65) + index)
        e.keyboardSetUnicodeString(stringLength:1,unicodeString:&letter)
    }
}

struct AltFilter {
    static let file = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/X87-Windows/keyboard/ignored-alt.txt")
    private let keys: Set<Int>
    init(letters: String = (try? String(contentsOf:AltFilter.file,encoding:.utf8)) ?? "CV") {
        let ignored = Set(letters.uppercased())
        keys = Set(zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ",letterKeys).compactMap {
            ignored.contains($0.0) ? $0.1 : nil
        })
    }
    func ignores(_ key: Int, _ flags: Mods, _ app: Context, _ physicalAlt: Mods) -> Bool {
        !app.remote && !app.id.isEmpty && flags.intersection(mainMods) == physicalAlt && keys.contains(key)
    }
}

final class Keyboard {
    var tap: CFMachPort?
    var paused = false { didSet { reset() } }
    var shiftSwitch = !UserDefaults.standard.bool(forKey:"noShift")
    var ready = false { didSet { if !ready { reset() } } }
    var weChatEnabled = !UserDefaults.standard.bool(forKey:"noWeChat")
    var physicalAlt: Mods = alt
    private(set) var caps = X87Caps()
    var capsChanged: ((Bool) -> Void)?
    private var altFilter = AltFilter()
    func reloadFilter() { altFilter = AltFilter() }
    private var stream = StreamKeys()
    private var pressed: [Int:Action] = [:]
    private var switchHeld = false
    private var ctrlHeld = false
    private var shiftPress: (Int,TimeInterval,pid_t)?
    private let fileMove = FileMove()
    private func commandEvent(_ down: Bool, _ flags: Mods, _ proxy: CGEventTapProxy?) {
        guard let e = CGEvent(keyboardEventSource:nil, virtualKey:CGKeyCode(kVK_Command),keyDown:down) else { return }
        e.type = .flagsChanged
        e.flags = replacing(flags,with: down ? [cmd,flags.intersection(shift)] : flags.intersection(shift))
        if let proxy = proxy { e.tapPostEvent(proxy) } else { e.post(tap:.cgSessionEventTap) }
    }
    func reset() {
        if switchHeld { commandEvent(false,[],nil) }
        caps.release()
        if paused { caps = X87Caps() }
        switchHeld = false
        shiftPress = nil
        ctrlHeld = false
        stream = StreamKeys()
        pressed.removeAll()
        fileMove.clear()
    }
    func install() -> Bool {
        guard X87.supported else { return false }
        let events: [CGEventType] = [.keyDown,.keyUp,.flagsChanged,.leftMouseDown,.leftMouseUp,
                                     .leftMouseDragged,.rightMouseDown,.otherMouseDown,.scrollWheel]
        let mask = events.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        tap = CGEvent.tapCreate(tap:.cghidEventTap,place:.headInsertEventTap,options:.defaultTap,
            eventsOfInterest:mask,callback:{ proxy,type,event,data in
                let keyboard = Unmanaged<Keyboard>.fromOpaque(data!).takeUnretainedValue()
                guard let out = keyboard.handle(proxy,type,event) else { return nil }
                return out === event ? .passUnretained(event) : .passRetained(out)
            },userInfo:Unmanaged.passUnretained(self).toOpaque())
        guard let tap = tap else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(),CFMachPortCreateRunLoopSource(nil,tap,0),.commonModes)
        CGEvent.tapEnable(tap:tap,enable:true)
        return CGEvent.tapIsEnabled(tap:tap)
    }
    func handle(_ proxy: CGEventTapProxy, _ type: CGEventType, _ e: CGEvent) -> CGEvent? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            reset()
            if let tap = tap { CGEvent.tapEnable(tap:tap,enable:true) }
            return e
        }
        guard ready, !paused else { return e }
        let flags = e.flags
        if type != .flagsChanged && type != .keyDown && type != .keyUp {
            shiftPress = nil
            if ctrlHeld && flags.contains(ctrl) && [.leftMouseDown,.leftMouseDragged,.leftMouseUp,.scrollWheel].contains(type),
               let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() {
                let context = Context(id:id)
                if !context.remote && !context.terminal {
                    e.flags = replacing(flags,with:flags.intersection(mainMods).subtracting(ctrl).union(cmd))
                }
            }
            return e
        }
        guard X87.accepts(e) else {
            if type != .keyUp { shiftPress = nil }
            if type == .flagsChanged && !flags.contains(ctrl) { ctrlHeld = false }
            return e
        }
        let key = Int(e.getIntegerValueField(.keyboardEventKeycode))
        guard let active = NSWorkspace.shared.frontmostApplication, let id = active.bundleIdentifier else { return e }
        let app = Context(id:id.lowercased()), pid = active.processIdentifier
        if type == .flagsChanged {
            if switchHeld && !flags.contains(alt) {
                commandEvent(false,flags,proxy)
                switchHeld = false
            }
            if key == kVK_Control || key == kVK_RightControl { ctrlHeld = flags.contains(ctrl) && !app.remote }
            let prev = shiftPress
            shiftPress = nil
            if (key == kVK_Shift || key == kVK_RightShift) && shiftSwitch && !app.remote {
                if flags.intersection(mainMods) == shift && pressed.isEmpty {
                    shiftPress = (key,ProcessInfo.processInfo.systemUptime,pid)
                } else if flags.intersection(mainMods).isEmpty, let (k,when,origin) = prev, k == key, origin == pid,
                          ProcessInfo.processInfo.systemUptime - when < 0.32 {
                    DispatchQueue.main.async { toggleLanguage() }
                }
            }
            if switchHeld { e.flags = replacing(flags,with:[cmd,flags.intersection(shift)]) }
            return e
        }
        shiftPress = nil
        let repeating = e.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if key == kVK_F18 {
            if app.remote {
                // A foreground change can race the device mapping by a few ms.
                caps.release()
                return translate(e,kVK_CapsLock,flags.intersection(mainMods))
            }
            if caps.press(type,repeating:repeating) { capsChanged?(caps.on) }
            return nil
        }
        if stream.route(e,type,key,app,pid) { return nil }
        if type == .keyUp || repeating {
            guard let rule = type == .keyUp ? pressed.removeValue(forKey:key) : pressed[key] else {
                caps.apply(e,key:key,app:app)
                return e
            }
            if case .key(let dest,let mods) = rule { return translate(e,dest,mods) }
            return nil
        }
        pressed[key] = nil
        guard !app.remote else { return e }
        if altFilter.ignores(key,flags,app,physicalAlt) {
            pressed[key] = .ignore
            return nil
        }
        if weChatEnabled && weChatKey(key,flags,app,physicalAlt),
           !NSRunningApplication.runningApplications(withBundleIdentifier:"com.tencent.xinWeChat").isEmpty {
            pressed[key] = .key(kVK_ANSI_A,ctrl)
            return translate(e,kVK_ANSI_A,ctrl)
        }
        let mods = flags
        let files = app.finder && [kVK_Return,kVK_ANSI_KeypadEnter,kVK_F2,kVK_Delete,kVK_ForwardDelete,
            kVK_ANSI_X,kVK_ANSI_V,kVK_ANSI_L,kVK_ANSI_H,kVK_UpArrow,kVK_Home,kVK_End].contains(key)
            && fileView(pid)
        let moving = files && key == kVK_ANSI_V && fileMove.ready()
        guard var rule = action(key,mods,app,files:files,moving:moving) else {
            caps.apply(e,key:key,app:app)
            return e
        }
        if rule == .switcher {
            if flags.contains(alt) && !switchHeld {
                commandEvent(true,flags,proxy)
                switchHeld = true
            }
            rule = .key(kVK_Tab,[cmd,flags.intersection(shift)])
        } else if rule == .cut {
            fileMove.begin()
            rule = .key(kVK_ANSI_C,cmd)
        } else if rule == .move {
            fileMove.clear()
            rule = .key(kVK_ANSI_V,[cmd,alt])
        } else if rule == .screenshot {
            rule = .key(kVK_ANSI_4,[ctrl,cmd,shift])
        }
        pressed[key] = rule
        if case .key(let dest,let out) = rule {
            if key == kVK_ANSI_C { fileMove.clear() }
            return translate(e,dest,out)
        }
        DispatchQueue.main.async {
            if rule == .input { toggleLanguage() } else { systemAction(rule,pid) }
        }
        return nil
    }
}
