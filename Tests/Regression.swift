import AppKit
import Carbon.HIToolbox

func regressionChecks(_ check: (Bool,String) -> Void) {
    let editor = Context(id:"com.apple.textedit")
    let terminal = Context(id:"com.apple.terminal")
    let finder = Context(id:"com.apple.finder")
    let moonlight = Context(id:"com.moonlight-stream.moonlight")
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    var front: pid_t = 101
    let move = FileMove(board:board,foreground:{ front })
    func copyFile() {
        board.clearContents()
        precondition(board.setString("file:///nonexistent-x87-fixture",forType:.fileURL))
    }

    move.begin(101,selected:false)
    copyFile()
    move.observe()
    check(!move.ready(101),"empty cut never promotes a later copy to move")
    move.begin(101,selected:true)
    move.cancelPending()
    copyFile()
    check(!move.ready(101),"intervening input cancels unconfirmed copy")
    move.begin(101,selected:true)
    copyFile()
    check(!move.ready(101),"paste cannot confirm a cut")
    move.observe()
    check(move.ready(101) && !move.ready(102),"confirmed file generation belongs to Finder")
    copyFile()
    check(!move.ready(101),"later clipboard owner cancels move")
    move.begin(101,selected:true)
    front = 102
    copyFile()
    move.observe()
    front = 101
    check(!move.ready(101),"focus changed during copy")
    move.begin(101,selected:true)
    board.clearContents()
    _ = board.setString("fixture",forType:.string)
    move.observe()
    check(!move.ready(101),"text copy cannot move a file")

    for key in [kVK_LeftArrow,kVK_RightArrow,kVK_UpArrow,kVK_DownArrow] {
        for mods: Mods in [ctrl,[ctrl,shift]] {
            check(needsFinderFocus(key,mods,finder) && action(key,mods,finder,files:true) == nil,
                  "Finder list preserves all Ctrl+arrows")
            check(action(key,mods,finder,files:false) == .key(key,mods.subtracting(ctrl).union(alt)),
                  "Finder rename fields retain text navigation")
        }
    }

    var toggles = 0
    let keyboard = Keyboard(fileMove:move,changeLanguage:{ toggles += 1 })
    keyboard.shiftSwitch = true
    keyboard.ready = true
    @discardableResult
    func send(_ key: Int, _ flags: Mods = [], _ type: CGEventType = .keyDown,
              repeatKey: Bool = false, in app: Context = Context(id:"com.apple.textedit"),
              pid: pid_t = 101) -> CGEvent? {
        let e = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key),keyDown:type != .keyUp)!
        e.type = type
        e.flags = flags
        if repeatKey { e.setIntegerValueField(.keyboardEventAutorepeat,value:1) }
        return keyboard.handleKey(nil,type,e,app,pid)
    }
    func tapShift() {
        send(kVK_Shift,shift,.flagsChanged)
        send(kVK_Shift,[],.flagsChanged)
        RunLoop.main.run(until:Date().addingTimeInterval(0.02))
    }
    send(kVK_ANSI_B)
    tapShift()
    send(kVK_ANSI_B,[],.keyUp)
    check(toggles == 0,"letter already held prevents Shift tap")
    send(kVK_Shift,shift,.flagsChanged)
    send(kVK_ANSI_B,shift)
    send(kVK_ANSI_B,shift,.keyUp)
    send(kVK_Shift,[],.flagsChanged)
    tapShift()
    check(toggles == 1,"Shift+B then solo Shift switches once")

    check(send(kVK_ANSI_V,ctrl)?.flags.contains(cmd) == true,"editor paste")
    check(send(kVK_ANSI_V,ctrl,repeatKey:true,in:terminal,pid:102) == nil,"no repeated paste in terminal")
    check(send(kVK_ANSI_V,[],.keyUp,in:terminal,pid:102) == nil,"no orphan up")
    check(send(kVK_ANSI_V,ctrl,in:terminal,pid:102)?.flags == ctrl,"new terminal shortcut stays Ctrl")
    send(kVK_ANSI_V,[],.keyUp,in:terminal,pid:102)
    send(kVK_F18)
    check(keyboard.caps.on,"Caps before disconnect")
    send(kVK_Control,ctrl,.flagsChanged)
    check(keyboard.mouseFlags(ctrl,.leftMouseDown,context:editor).contains(cmd),"X87 Ctrl+click")
    keyboard.suspend()
    check(!keyboard.ready,"device loss suspends mapping")
    keyboard.ready = true
    check(keyboard.mouseFlags(ctrl,.leftMouseDown,context:editor) == ctrl,"no stale X87 Ctrl on built-in click")
    send(kVK_F18)
    check(!keyboard.caps.on,"first Caps after lost up works")
    send(kVK_F18,[],.keyUp)

    for (i,app) in [editor,finder,terminal,moonlight].enumerated() {
        for (type,auto) in [(CGEventType.keyDown,false),(.keyDown,true),(.keyUp,false)] {
            let e = send(kVK_Space,[],type,repeatKey:auto,in:app,pid:pid_t(i+101))
            check(e?.type == type && e?.flags.isEmpty == true &&
                  e?.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Space) &&
                  e?.getIntegerValueField(.keyboardEventAutorepeat) == (auto ? 1:0),"space passes through")
        }
    }

    let session = TapSession()
    var steps = [String]()
    func tick(_ trusted: Bool, _ listening: Bool, paused: Bool = false, success: Bool = true) {
        session.reconcile(trusted:trusted,listening:listening,paused:paused,
            stop:{ steps.append("stop") },install:{ steps.append("install"); return success },
            start:{ steps.append("start") })
    }
    tick(true,false)
    tick(true,true)
    check(session.active && steps == ["install","start"],"healthy tap not duplicated")
    steps = []
    tick(true,false)
    check(session.active && steps == ["stop","install","start"],"lost tap recovered")
    steps = []
    tick(false,true)
    tick(false,false)
    check(!session.active && steps == ["stop"],"permission revoked: stop exactly once")
    tick(true,false,success:false)
    check(!session.active,"failed tap not marked active")
    steps = []
    tick(true,false,paused:true)
    check(session.active && steps == ["install"],"recovery preserves pause")

    for (remote,swap,expected) in [(false,true,Modifiers.State.mapped),(false,false,.capsOnly),
                                   (true,true,.stream),(true,false,.empty)] {
        for value in [Modifiers.State.mapped,.stream,.empty,.capsOnly] {
            let result = value.verified(remote:remote,swap:swap)
            check(result == (value == expected ? expected : .error),"only requested device layout is ready")
        }
        check(Modifiers.State.other.verified(remote:remote,swap:swap) == .other,"foreign mapping preserved")
    }
}
