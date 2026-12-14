import AppKit
import Carbon.HIToolbox

@main struct StreamCheck {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        var delivered: [Int] = []
        let monitor = NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.keyUp]) { event in
            let code = Int(event.keyCode)
            if event.type == .keyDown {
                guard event.modifierFlags.contains(.control),!event.modifierFlags.contains(.command) else {
                    fatalError("unexpected modifiers")
                }
                delivered.append(code)
            } else { delivered.append(1000+code) }
            return nil
        }
        app.finishLaunching()
        var stream = StreamKeys()
        let client = Context(id:"com.moonlight-stream.moonlight")
        let tests = [kVK_ANSI_A,kVK_ANSI_C,kVK_ANSI_V]
        for key in tests {
            let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key),keyDown:true)!
            down.flags = Mods(rawValue:0x40001)
            let up = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key),keyDown:false)!
            up.flags = []
            precondition(!stream.route(down,.keyDown,key,Context(id:"com.apple.finder"),getpid()))
            precondition(!stream.route(down,.keyDown,key,Context(id:"com.youqu.todesk.mac"),getpid()))
            precondition(stream.route(down,.keyDown,key,client,getpid()))
            precondition(stream.route(up,.keyUp,key,client,getpid()))
        }
        // The real client releases its keys on losing focus. A late repeat
        // or key-up must not go into the newly active local application.
        var state = KeyState()
        state.focus(getpid())
        let key = kVK_ANSI_A
        let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key),keyDown:true)!
        down.flags = ctrl
        precondition(!state.consumeTail(key,.keyDown,repeating:false))
        precondition(state.stream.route(down,.keyDown,key,client,getpid()))
        state.focus(getpid()+1)
        precondition(state.stream.held.isEmpty)
        precondition(state.consumeTail(key,.keyDown,repeating:true))
        precondition(state.consumeTail(key,.keyUp,repeating:false))
        precondition(!state.consumeTail(key,.keyDown,repeating:false))
        let expected = tests.flatMap{ [$0,1000+$0] } + [key]
        let until = Date().addingTimeInterval(0.6)
        while let ev = app.nextEvent(matching:.any,until:until,inMode:.default,dequeue:true) {
            app.sendEvent(ev)
            if Date() >= until || delivered.count == expected.count { break }
        }
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        print("loopback, own PID only:",delivered)
        precondition(delivered == expected)
    }
}
