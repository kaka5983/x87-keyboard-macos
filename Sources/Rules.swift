import Cocoa
import Carbon.HIToolbox

typealias Mods = CGEventFlags
let ctrl = Mods.maskControl, cmd = Mods.maskCommand, alt = Mods.maskAlternate, shift = Mods.maskShift
let mainMods: Mods = [ctrl, cmd, alt, shift]
enum Action: Equatable {
    case key(Int, Mods), switcher, finder, monitor, settings, desktop
    case left, right, maximize, minimize, cut, move, input, screenshot, ignore
}

struct Context {
    let id: String
    var finder: Bool { id == "com.apple.finder" }
    var remote: Bool {
        ["com.youqu.todesk", "com.utmapp.", "com.moonlight-stream.", "com.microsoft.rdc",
         "com.microsoft.windowsapp", "com.parallels.", "com.vmware.", "org.virtualbox.",
         "com.apple.screensharing", "com.citrix.", "com.teamviewer.", "com.anydesk.",
         "com.rustdesk.", "com.carriez.rustdesk", "com.oray.", "org.winehq.", "com.codeweavers.",
         "com.jumpdesktop.", "com.parsecgaming.", "com.realvnc.", "com.todesk.",
         "com.apple.loginwindow", "com.apple.securityagent"].contains { id.hasPrefix($0) }
    }
    var terminal: Bool {
        ["com.apple.terminal", "com.googlecode.iterm2", "dev.warp.warp-stable", "com.mitchellh.ghostty",
         "io.alacritty", "net.kovidgoyal.kitty", "com.github.wez.wezterm", "co.zeit.hyper",
         "com.termius-dmg.mac", "com.termius.mac", "com.panic.prompt"].contains(id)
    }
    var browser: Bool {
        ["com.apple.safari", "com.google.chrome", "com.microsoft.edgemac", "org.mozilla.firefox",
         "com.brave.browser", "com.operasoftware.", "company.thebrowser.browser", "com.citrolabs.ego",
         "com.vivaldi.", "org.chromium."].contains { id.hasPrefix($0) }
    }
    var code: Bool { id.hasPrefix("com.microsoft.vscode") || id.hasPrefix("com.todesktop.") || id.hasPrefix("com.jetbrains.") }
}

func needsFinderFocus(_ key: Int, _ flags: Mods, _ app: Context) -> Bool {
    guard app.finder else { return false }
    let base = flags.intersection(mainMods).subtracting(shift)
    switch key {
    case kVK_ANSI_X,kVK_ANSI_V,kVK_ANSI_L,kVK_ANSI_H,kVK_LeftArrow,kVK_RightArrow,kVK_DownArrow:
        return base == ctrl
    case kVK_UpArrow: return base == ctrl || base == alt
    case kVK_Return,kVK_ANSI_KeypadEnter,kVK_F2,kVK_Delete,kVK_ForwardDelete,kVK_Home,kVK_End,kVK_F3:
        return true
    default: return false
    }
}

// Only translate well-defined shortcuts. Keep other combinations available to each app.
func action(_ k: Int, _ flags: Mods, _ app: Context, files: Bool = false, moving: Bool = false) -> Action? {
    if app.remote || app.id.isEmpty { return nil }
    let mods = flags.intersection(mainMods), base = mods.subtracting(shift)
    let shifted = mods.contains(shift), s: Mods = shifted ? shift : []
    if base == alt || base == cmd {
        // The X87's firmware can exchange the two keys adjacent to Ctrl.
        switch k {
        case kVK_Tab: return .switcher
        case kVK_F4: return .key(kVK_ANSI_W, app.browser ? [cmd,shift] : cmd)
        case kVK_ANSI_E where !shifted: return .finder
        case kVK_ANSI_D where !shifted && base == cmd: return .desktop
        case kVK_ANSI_S where shifted: return .screenshot
        case kVK_Space where !shifted: return .input
        case kVK_ANSI_I where !shifted: return .settings
        case kVK_Return where files: return .key(kVK_ANSI_I, cmd)
        default: break
        }
        if base == cmd {
            switch k {
            case kVK_ANSI_L where !shifted: return .key(kVK_ANSI_Q, [ctrl,cmd])
            case kVK_ANSI_S, kVK_ANSI_R: return .key(kVK_Space, cmd)
            case kVK_LeftArrow where !shifted: return .left
            case kVK_RightArrow where !shifted: return .right
            case kVK_UpArrow where !shifted: return .maximize
            case kVK_DownArrow where !shifted: return .minimize
            case kVK_ANSI_M where !shifted: return .key(kVK_ANSI_M, [cmd,alt])
            default: break
            }
        }
        if base == alt && !shifted {
            switch k {
            case kVK_LeftArrow where app.browser || app.finder: return .key(kVK_ANSI_LeftBracket, cmd)
            case kVK_RightArrow where app.browser || app.finder: return .key(kVK_ANSI_RightBracket, cmd)
            case kVK_UpArrow where files: return .key(kVK_UpArrow, cmd)
            case kVK_ANSI_D where app.browser: return .key(kVK_ANSI_L, cmd)
            default: break
            }
        }
    }
    if mods == [ctrl,shift] && k == kVK_Escape { return .monitor }
    if mods == [ctrl,alt] && k == kVK_ForwardDelete { return .key(kVK_Escape,[cmd,alt]) }
    if base == ctrl && k == kVK_Space && !shifted { return .input }
    if app.terminal {
        if mods == [ctrl,shift] && [kVK_ANSI_C,kVK_ANSI_V,kVK_ANSI_T,kVK_ANSI_N,kVK_ANSI_W].contains(k) {
            return .key(k, cmd)
        }
        return nil
    }
    if app.finder && files {
        switch (k,mods) {
        case (kVK_F2, []): return .key(kVK_Return, [])
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []): return .key(kVK_DownArrow,cmd)
        case (kVK_ForwardDelete, []): return .key(kVK_Delete,cmd)
        case (kVK_Delete, []): return .key(kVK_ANSI_LeftBracket,cmd)
        case (kVK_ANSI_X, ctrl): return .cut
        case (kVK_ANSI_V, ctrl) where moving: return .move
        case (kVK_ANSI_L, ctrl): return .key(kVK_ANSI_G,[cmd,shift])
        case (kVK_ANSI_H, ctrl): return .key(kVK_ANSI_Period,[cmd,shift])
        default: break
        }
    }
    if base.isEmpty {
        if !files {
            if k == kVK_Home { return .key(kVK_LeftArrow,[cmd,s]) }
            if k == kVK_End { return .key(kVK_RightArrow,[cmd,s]) }
        }
        if app.browser {
            if k == kVK_F5 { return .key(kVK_ANSI_R,[cmd,s]) }
            if k == kVK_F6 { return .key(kVK_ANSI_L,cmd) }
            if k == kVK_F11 { return .key(kVK_ANSI_F,[ctrl,cmd]) }
        }
        if shifted && k == kVK_Help { return .key(kVK_ANSI_V,cmd) }
        if shifted && k == kVK_ForwardDelete && !app.finder { return .key(kVK_ANSI_X,cmd) }
        if k == kVK_F3 && !files && !app.code { return .key(kVK_ANSI_G,[cmd,s]) }
        if k == kVK_F13 { return .key(shifted ? kVK_ANSI_4 : kVK_ANSI_3,[ctrl,shift,cmd]) }
        return nil
    }
    guard base == ctrl else { return nil }
    switch k {
    case kVK_Tab: return nil  // Ctrl+Tab already cycles tabs.
    case kVK_F4: return .key(kVK_ANSI_W,cmd)
    case kVK_Help: return .key(kVK_ANSI_C,cmd)
    case kVK_ANSI_Y where !shifted: return .key(kVK_ANSI_Z,[cmd,shift])
    case kVK_ANSI_H where app.browser && !shifted: return .key(kVK_ANSI_H,[cmd,shift])
    case kVK_ANSI_H where !files && !shifted: return .key(kVK_ANSI_F,[cmd,alt])
    case kVK_ANSI_V where shifted && !app.browser && !app.code: return .key(k,[cmd,shift,alt])
    case kVK_PageUp: return .key(kVK_Tab,[ctrl,shift])
    case kVK_PageDown: return .key(kVK_Tab,ctrl)
    case kVK_ANSI_J where app.browser: return .key(kVK_ANSI_J,[cmd,shift])
    case kVK_ANSI_D where app.finder: return nil
    case kVK_ANSI_K where app.browser: return .key(kVK_ANSI_L,cmd)
    case kVK_F5 where app.browser: return .key(kVK_ANSI_R,[cmd,shift])
    case kVK_Home where !files: return .key(kVK_UpArrow,[cmd,s])
    case kVK_End where !files: return .key(kVK_DownArrow,[cmd,s])
    case kVK_LeftArrow,kVK_RightArrow,kVK_UpArrow,kVK_DownArrow,kVK_Delete,kVK_ForwardDelete:
        return files ? nil : .key(k,[alt,s])
    case kVK_ANSI_A,kVK_ANSI_B,kVK_ANSI_C,kVK_ANSI_D,kVK_ANSI_E,kVK_ANSI_F,kVK_ANSI_G,
         kVK_ANSI_I,kVK_ANSI_J,kVK_ANSI_K,kVK_ANSI_L,kVK_ANSI_N,kVK_ANSI_O,kVK_ANSI_P,
         kVK_ANSI_R,kVK_ANSI_S,kVK_ANSI_T,kVK_ANSI_U,kVK_ANSI_V,kVK_ANSI_W,kVK_ANSI_X,
         kVK_ANSI_Z,kVK_ANSI_0,kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,
         kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9,kVK_ANSI_Equal,kVK_ANSI_Minus,
         kVK_ANSI_KeypadPlus,kVK_ANSI_KeypadMinus,kVK_ANSI_Keypad0,kVK_ANSI_Slash,
         kVK_ANSI_Comma,kVK_ANSI_LeftBracket,kVK_ANSI_RightBracket,kVK_Return:
        return .key(k,[cmd,s])
    default: return nil
    }
}
