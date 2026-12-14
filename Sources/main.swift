import AppKit
import Carbon.HIToolbox

final class Agent: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let keyboard = Keyboard()
    private let modifiers = Modifiers()
    private var layout = Modifiers.State.absent
    var status: NSStatusItem!
    private var healthTimer: Timer?
    private let session = TapSession()
    private var active: Bool { session.active }
    private var remote = false
    private var applying = false
    func applicationDidFinishLaunching(_ note: Notification) {
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        keyboard.capsChanged = { [weak self] locked in
            self?.modifiers.capsChanged(locked)
            self?.display()
        }
        keyboard.tapFailed = { [weak self] in self?.check() }
        foreground()
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(foreground),
            name:NSWorkspace.didActivateApplicationNotification,object:nil)
        modifiers.changed = { [weak self] result in
            guard let self = self else { return }
            self.applying = false
            self.layout = result
            if self.active && !self.keyboard.paused &&
                result == .target(remote:self.remote,swap:self.modifiers.correctAlt) {
                self.keyboard.ready = true
            } else {
                self.keyboard.suspend()
            }
            self.display()
        }
        updateSession()
        display()
        healthTimer = Timer.scheduledTimer(withTimeInterval:4,repeats:true) { [weak self] _ in
            guard let self else { return }
            if self.updateSession() { self.display() }
        }
        if !AXIsProcessTrusted() && !UserDefaults.standard.bool(forKey:"asked") {
            UserDefaults.standard.set(true,forKey:"asked")
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(clear),
            name:NSWorkspace.willSleepNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(clear),
            name:NSWorkspace.sessionDidResignActiveNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),
            name:NSWorkspace.didWakeNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),
            name:NSWorkspace.sessionDidBecomeActiveNotification,object:nil)
    }
    @objc func clear() { keyboard.reset() }
    @objc func foreground() {
        guard let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier else {
            keyboard.focus(nil,remote:false)
            return
        }
        let next = Context(id:id.lowercased()).remote
        keyboard.focus(front.processIdentifier,remote:next)
        guard next != remote else { return }
        remote = next
        applying = active && !keyboard.paused
        modifiers.foreground(next)
        if active { display() }
    }
    @objc func wake() {
        updateSession()
        foreground()
        modifiers.refresh(after:0.35)
        display()
    }
    func applicationWillTerminate(_ note: Notification) {
        healthTimer?.invalidate()
        keyboard.detach()
        modifiers.stop()
    }
    @discardableResult private func updateSession() -> Bool {
        let changed = session.reconcile(trusted:AXIsProcessTrusted(),listening:keyboard.listening,paused:keyboard.paused,
            stop:{ self.keyboard.detach(); self.modifiers.stop() },
            install:{ self.keyboard.install() },
            start:{ self.modifiers.start(locked:self.keyboard.caps.on) })
        if !active { applying = false; layout = .absent }
        return changed
    }
    var statusText: String {
        if !X87.supported { return "系统不支持识别按键来源" }
        if !active { return AXIsProcessTrusted() ? "无法启用，请重新检查" : "需辅助功能权限" }
        if keyboard.paused { return "已暂停" }
        if applying { return "切换键位中" }
        if layout == .absent {
            let locations = X87.candidates()
            if locations.isEmpty { return "等待蓝牙连接" }
            if X87.location == nil && locations.count > 1 { return "请只连接一把 X87 再绑定" }
            if X87.select(from:locations,saved:X87.location) == nil { return "等待已绑定的 X87" }
        }
        if layout == .other { return "检测到其他映射，已停止改键" }
        if !keyboard.ready { return "映射未就绪，请重新检查" }
        return remote ? "已连接 · 远程模式" : "已连接 · 本地模式"
    }
    func display() {
        status.button?.title = !active ? "X87 !" : keyboard.paused ? "X87 ‖" :
            applying ? "X87 …" : !keyboard.ready ? (layout == .absent ? "X87 …" : "X87 !") :
            keyboard.caps.on && !remote ? "X87 ⇪" : "X87"
        status.button?.toolTip = X87.product + " · " + statusText
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        updateSession()
        menu.removeAllItems()
        func add(_ title: String, _ sel: Selector? = nil, _ check: Bool = false) {
            let item = NSMenuItem(title:title,action:sel,keyEquivalent:"")
            item.target = self
            item.state = check ? .on : .off
            menu.addItem(item)
        }
        add(X87.product + " · " + statusText)
        menu.addItem(.separator())
        if active {
            add(keyboard.paused ? "恢复 Windows 快捷键" : "暂停 Windows 快捷键", #selector(pause))
            add(remote ? "Caps Lock · 远程原键" : "Caps Lock · 本机切换大小写",nil,keyboard.caps.on && !remote)
            add("单按 Shift 切换中英文", #selector(language), keyboard.shiftSwitch)
            add("Alt+A 调用微信截图", #selector(weChat), keyboard.weChatEnabled)
            add("本机忽略的 Alt 组合键…", #selector(editFilter))
            add("校正 Win 与 Alt 位置", #selector(swap), modifiers.correctAlt)
            if keyboard.paused { add("重新绑定唯一连接的 X87", #selector(rebind)) }
        } else {
            add("打开「辅助功能」授权", #selector(access))
        }
        add("重新检查", #selector(check))
        add("按键对照和恢复方法", #selector(help))
        menu.addItem(.separator())
        add("退出 X87 键盘助手", #selector(quit))
    }
    @objc func check() {
        keyboard.reloadFilter()
        updateSession()
        foreground()
        if active && !keyboard.paused { modifiers.refresh() }
        display()
    }
    @objc func pause() {
        keyboard.ready = false
        applying = false
        keyboard.paused.toggle()
        if keyboard.paused { modifiers.stop() }
        else { keyboard.reloadFilter(); modifiers.start(locked:keyboard.caps.on) }
        display()
    }
    @objc func weChat() {
        keyboard.weChatEnabled.toggle()
        UserDefaults.standard.set(!keyboard.weChatEnabled,forKey:"noWeChat")
    }
    @objc func editFilter() {
        let file = AltFilter.file
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            if !FileManager.default.fileExists(atPath:file.path) {
                try Data("CV\n".utf8).write(to:file,options:.withoutOverwriting)
            }
            NSWorkspace.shared.open(file)
        } catch { NSAlert(error:error).runModal() }
    }
    @objc func language() {
        keyboard.shiftSwitch.toggle()
        UserDefaults.standard.set(!keyboard.shiftSwitch,forKey:"noShift")
    }
    @objc func swap() {
        UserDefaults.standard.set(modifiers.correctAlt,forKey:"nativeOrder")
        applying = active && !keyboard.paused
        modifiers.refresh()
        display()
    }
    @objc func rebind() {
        guard keyboard.paused else { return }
        let alert = NSAlert()
        alert.messageText = X87.bindIfUnique(replacing:true)
            ? "已绑定，请点「恢复 Windows 快捷键」" : "请只连接一把 X87 V2 BT1 再试"
        alert.runModal()
    }
    @objc func access() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func help() {
        if let file = Bundle.main.url(forResource:"按键说明",withExtension:"txt") { NSWorkspace.shared.open(file) }
    }
    @objc func quit() { NSApp.terminate(nil) }
}

if CommandLine.arguments.contains("--restore-keys") {
    let result = Modifiers().set(false)
    print(result.rawValue)
    exit(result == .empty || result == .absent ? 0 : 1)
}
if CommandLine.arguments.contains("--check") {
    let candidates = X87.candidates()
    print(X87.product,"candidates:",candidates.count,"unique match:",X87.select(from:candidates,saved:X87.location) != nil)
    print("senderAPI:", X87.supported, "AX:",AXIsProcessTrusted(),"layout:",Modifiers().state().rawValue)
    exit(0)
}
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier:id).contains(where:{ $0.processIdentifier != getpid() }) {
    exit(0)
}
let app = NSApplication.shared
let delegate = Agent()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
