import AppKit
import Carbon.HIToolbox

func toggleLanguage() {
    let abc = "com.apple.keylayout.ABC", zh = "com.apple.inputmethod.SCIM.ITABC"
    guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
          let prop = TISGetInputSourceProperty(current,kTISPropertyInputSourceID) else { return }
    let id = Unmanaged<CFString>.fromOpaque(prop).takeUnretainedValue() as String
    guard id == abc || id == zh else { return }
    let query = [kTISPropertyInputSourceID!: id == abc ? zh : abc] as CFDictionary
    if let choices = TISCreateInputSourceList(query,false)?.takeRetainedValue() as? [TISInputSource],
       let target = choices.first { TISSelectInputSource(target) }
}

func attr(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}

func frontAX(_ pid: pid_t) -> AXUIElement {
    let ax = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(ax, 0.055)
    return ax
}

struct FinderFocus {
    let files: Bool
    let selected: Bool
    static let other = FinderFocus(files:false,selected:false)
}

func finderFocus(_ pid: pid_t, checkSelection: Bool) -> FinderFocus {
    guard let elem = attr(frontAX(pid), kAXFocusedUIElementAttribute),
          CFGetTypeID(elem) == AXUIElementGetTypeID(),
          let role = attr(elem as! AXUIElement, kAXRoleAttribute) as? String,
          ["AXOutline","AXList","AXScrollArea","AXTable","AXColumn","AXRow","AXCell","AXGrid",
           "AXGroup","AXBrowser","AXImage","AXLayoutArea","AXCollection","AXIcon","AXWindow"].contains(role)
        else { return .other }
    let focus = elem as! AXUIElement
    // Ask for counts only; do not fetch names, paths, or clipboard contents.
    let selected = checkSelection && (
        [kAXSelectedChildrenAttribute,kAXSelectedRowsAttribute,kAXSelectedCellsAttribute].contains { key in
            var count = 0
            return AXUIElementGetAttributeValueCount(focus,key as CFString,&count) == .success && count > 0
        } || attr(focus,kAXSelectedAttribute) as? Bool == true)
    return FinderFocus(files:true,selected:selected)
}

func positionWindow(_ task: Action, _ pid: pid_t) {
    guard let obj = attr(frontAX(pid), kAXFocusedWindowAttribute),
          CFGetTypeID(obj) == AXUIElementGetTypeID() else { return }
    let window = obj as! AXUIElement
    if task == .minimize {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        return
    }
    guard let first = NSScreen.screens.first,
          let pos = attr(window,kAXPositionAttribute), let size = attr(window,kAXSizeAttribute),
          CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return }
    var p = CGPoint.zero, z = CGSize.zero
    guard AXValueGetValue(pos as! AXValue, .cgPoint, &p), AXValueGetValue(size as! AXValue, .cgSize, &z) else { return }
    let bounds = CGRect(x:p.x,y:first.frame.maxY - p.y - z.height,width:z.width,height:z.height)
    func overlap(_ display: NSScreen) -> CGFloat {
        let area = display.frame.intersection(bounds)
        return area.isNull ? 0 : area.width * area.height
    }
    guard let screen = NSScreen.screens.max(by: {overlap($0) < overlap($1)}) else { return }
    let r = screen.visibleFrame
    z = CGSize(width:task == .maximize ? r.width : floor(r.width/2),height:r.height)
    p = CGPoint(x:task == .right ? r.maxX-z.width : r.minX,y:first.frame.maxY-r.maxY)
    if let sz = AXValueCreate(.cgSize,&z), let point = AXValueCreate(.cgPoint,&p) {
        AXUIElementSetAttributeValue(window,kAXSizeAttribute as CFString,sz)
        AXUIElementSetAttributeValue(window,kAXPositionAttribute as CFString,point)
        AXUIElementSetAttributeValue(window,kAXSizeAttribute as CFString,sz)
    }
}

func systemAction(_ a: Action, _ pid: pid_t) {
    let space = NSWorkspace.shared
    switch a {
    case .finder:
        space.open(FileManager.default.homeDirectoryForCurrentUser)
    case .settings, .monitor:
        let id = a == .monitor ? "com.apple.ActivityMonitor" : "com.apple.systempreferences"
        if let url = space.urlForApplication(withBundleIdentifier: id) {
            space.openApplication(at:url,configuration:.init())
        }
    case .desktop:
        let p = Process()
        p.executableURL = URL(fileURLWithPath:"/System/Applications/Mission Control.app/Contents/MacOS/Mission Control")
        p.arguments = ["1"]
        try? p.run()
    case .left,.right,.maximize,.minimize: positionWindow(a,pid)
    default: break
    }
}
