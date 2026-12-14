import AppKit
import Carbon.HIToolbox

@main struct OfflineCheck {
    static func main() {
        let normal = Context(id:"com.apple.textedit")
        let finder = Context(id:"com.apple.finder")
        let term = Context(id:"com.apple.terminal")
        let browser = Context(id:"com.citrolabs.ego.lite")
        var count = 0
        func check(_ ok: Bool, _ label: String) {
            precondition(ok,"FAILED: \(label)")
            count += 1
        }
        check(X87.select(from:[],saved:nil) == nil,"no keyboard")
        check(X87.select(from:[0],saved:nil) == nil,"missing location is unsafe")
        check(X87.select(from:[42],saved:nil) == 42,"one matching device")
        check(X87.select(from:[42,99],saved:nil) == nil,"never guess between two keyboards")
        check(X87.select(from:[42,99],saved:99) == 99,"binding survives reconnect")
        check(X87.select(from:[42],saved:99) == nil,"do not silently switch keyboards")
        check(!X87.accepts(CGEvent(keyboardEventSource:nil,virtualKey:8,keyDown:true)!), "ignore software input")
        for key in [kVK_ANSI_C,kVK_ANSI_X,kVK_ANSI_V,kVK_ANSI_A,kVK_ANSI_S,kVK_ANSI_Z,kVK_ANSI_W] {
            for down in [true,false] {
                let e = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key),keyDown:down)!
                e.flags = Mods(rawValue:ctrl.rawValue | 1)
                guard case .key(let dest,let mods) = action(key,e.flags,normal) else { fatalError("missing shortcut") }
                let mapped = translate(e,dest,mods)
                let n = NSEvent(cgEvent:mapped)!
                check(n.modifierFlags.contains(.command) && !n.modifierFlags.contains(.control)
                        && n.keyCode == key && n.type == (down ? .keyDown : .keyUp),"AppKit \(key) \(down)")
            }
        }
        for id in ["com.youqu.todesk.mac","com.utmapp.utm","com.moonlight-stream.moonlight","com.microsoft.rdc.macos"] {
            let remote = Context(id:id)
            check(action(kVK_ANSI_C,ctrl,remote)==nil && action(kVK_Tab,alt,remote)==nil &&
                action(kVK_Home,[],remote)==nil && action(kVK_F4,alt,remote)==nil,"remote \(id)")
        }
        for key in [kVK_ANSI_C,kVK_ANSI_D,kVK_ANSI_Z,kVK_ANSI_L,kVK_ANSI_A] {
            check(action(key,ctrl,term)==nil,"shell \(key)")
        }
        check(action(kVK_ANSI_V,[ctrl,shift],term) == .key(kVK_ANSI_V,cmd),"terminal paste")
        check(action(kVK_ANSI_Y,ctrl,normal) == .key(kVK_ANSI_Z,[cmd,shift]),"redo")
        check(action(kVK_Home,[ctrl,shift],normal) == .key(kVK_UpArrow,[cmd,shift]),"select to start")
        check(action(kVK_End,shift,normal) == .key(kVK_RightArrow,[cmd,shift]),"select to line end")
        check(action(kVK_LeftArrow,ctrl,normal) == .key(kVK_LeftArrow,alt),"word back")
        check(action(kVK_Delete,ctrl,normal) == .key(kVK_Delete,alt),"delete word")
        check(action(kVK_Tab,alt,normal) == .switcher,"Alt Tab")
        check(action(kVK_F4,alt,normal) == .key(kVK_ANSI_W,cmd),"close")
        check(action(kVK_ANSI_E,cmd,normal) == .finder,"Win E")
        check(action(kVK_ANSI_S,[shift,cmd],normal) == .screenshot,"Win Shift S")
        check(action(kVK_F5,[],browser) == .key(kVK_ANSI_R,cmd),"reload")
        check(action(kVK_Return,[],finder,files:true) == .key(kVK_DownArrow,cmd),"open selection")
        check(action(kVK_Return,[],finder,files:false)==nil && action(kVK_ForwardDelete,[],finder,files:false)==nil,"rename field")
        check(action(kVK_ANSI_V,ctrl,finder,files:true,moving:false) == .key(kVK_ANSI_V,cmd),"normal copy")
        check(action(kVK_ANSI_V,ctrl,finder,files:true,moving:true) == .move,"move selection")
        let f5 = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_F5),keyDown:true)!
        f5.flags = .maskSecondaryFn
        let reload = NSEvent(cgEvent:translate(f5,kVK_ANSI_R,cmd))!
        check(reload.keyCode == kVK_ANSI_R && reload.modifierFlags.contains(.command) && !reload.modifierFlags.contains(.function),"F5 event")
        let moonlight = Context(id:"com.moonlight-stream.moonlight")
        var lock = X87Caps()
        check(lock.press(.keyDown,repeating:false) && lock.on,"single press enables caps")
        check(!lock.press(.keyDown,repeating:true) && lock.on,"hold must not toggle")
        check(!lock.press(.keyUp,repeating:false) && lock.on,"release must not toggle")
        for (key,upper,lower) in [(kVK_ANSI_A,"A","a"),(kVK_ANSI_C,"C","c"),(kVK_ANSI_V,"V","v"),(kVK_ANSI_Z,"Z","z")] {
            for (flags,expected) in [(Mods(),upper),(shift,lower)] {
                let e = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key),keyDown:true)!
                e.flags = flags
                lock.apply(e,key:key,app:normal)
                check(NSEvent(cgEvent:e)?.characters == expected,"Caps and Shift letter case")
            }
            for (flags,ctx) in [(ctrl,normal),(cmd,normal),(alt,normal),(Mods(),moonlight),(shift,moonlight)] {
                let e = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key),keyDown:true)!
                e.flags = flags
                lock.apply(e,key:key,app:ctx)
                check(e.flags == flags,"Caps preserves shortcuts and remote input")
            }
        }
        let number = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_1),keyDown:true)!
        number.flags = []
        lock.apply(number,key:kVK_ANSI_1,app:normal)
        check(number.flags.isEmpty && NSEvent(cgEvent:number)?.characters == "1","caps preserves digits")
        check(lock.press(.keyDown,repeating:false) && !lock.on,"second press restores original input")
        let filter = AltFilter(letters:"CV")
        let physicalAlt = Keyboard().physicalAlt
        check(physicalAlt == alt && weChatKey(kVK_ANSI_A,alt,normal,physicalAlt),"Alt+A on corrected layout")
        check(!filter.ignores(kVK_ANSI_A,alt,normal,physicalAlt),"WeChat remains available")
        for k in [kVK_ANSI_C,kVK_ANSI_V] {
            for context in [normal,finder,term,browser] {
                check(filter.ignores(k,alt,context,physicalAlt),"suppress Option character")
                check(filter.ignores(k,[alt,.maskAlphaShift],context,physicalAlt),"suppress with Caps Lock")
                for mods: Mods in [[],ctrl,cmd,[alt,shift],[alt,ctrl]] {
                    check(!filter.ignores(k,mods,context,physicalAlt),"unrelated input passes")
                }
            }
            check(!filter.ignores(k,alt,moonlight,physicalAlt),"Moonlight still receives Alt")
        }
        check(weChatKey(kVK_ANSI_A,cmd,normal,cmd),"fallback layout")
        check(!weChatKey(kVK_ANSI_A,ctrl,normal,cmd),"Ctrl+A is select all")
        check(!weChatKey(kVK_ANSI_A,[ctrl,cmd],normal,cmd),"leave chord alone")
        check(!weChatKey(kVK_ANSI_A,alt,normal,cmd),"keep physical Win separate")
        check(!weChatKey(kVK_ANSI_A,cmd,moonlight,cmd),"no screenshots over Moonlight")
        check(!weChatKey(kVK_ANSI_A,cmd,Context(id:"com.youqu.todesk.mac"),cmd),"no screenshots over ToDesk")
        check(weChatKey(kVK_ANSI_A,alt,normal,alt),"optional firmware layout")
        for down in [true,false] {
            let input = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:down)!
            input.flags = Mods(rawValue:0x100008)
            let output = NSEvent(cgEvent:translate(input,kVK_ANSI_A,ctrl))!
            check(output.modifierFlags.intersection([.command,.control,.option,.shift]) == .control && output.keyCode == 0 && output.type == (down ? .keyDown : .keyUp),"WeChat event")
        }
        regressionChecks(check)
        print("OK: \(count) offline checks. No keys posted.")
    }
}
