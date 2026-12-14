import AppKit

// Draw a keycap at each native pixel size. No downloaded icons or fonts.
let folder = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed:CGFloat(hex >> 16)/255,green:CGFloat((hex >> 8) & 255)/255,
            blue:CGFloat(hex & 255)/255,alpha:1)
}
func tile(_ bounds: NSRect, _ radius: CGFloat, _ top: Int, _ bottom: Int) {
    let path = NSBezierPath(roundedRect:bounds,xRadius:radius,yRadius:radius)
    NSGradient(starting:color(bottom),ending:color(top))!.draw(in:path,angle:90)
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let px = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:px,pixelsHigh:px,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let context = NSGraphicsContext(bitmapImageRep:image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x:CGFloat(px)/1024,y:CGFloat(px)/1024)
        tile(NSRect(x:92,y:84,width:840,height:840),192,0x263957,0x0B1527)
        tile(NSRect(x:149,y:174,width:726,height:690),150,0x617DA7,0x354B6F)
        tile(NSRect(x:163,y:245,width:698,height:616),136,0x344E75,0x182A46)
        let arrow = NSBezierPath()
        arrow.move(to:NSPoint(x:512,y:730))
        for (x,y) in [(736,510),(610,510),(610,433),(414,433),(414,510),(288,510)] {
            arrow.line(to:NSPoint(x:x,y:y))
        }
        arrow.close()
        color(0xEEF9FF).setFill()
        arrow.fill()
        tile(NSRect(x:414,y:339,width:196,height:52),12,0xA3FBE3,0x51E9C0)
        tile(NSRect(x:707,y:719,width:70,height:70),35,0xC6FFF0,0x43F2B7)
        NSGraphicsContext.restoreGraphicsState()
        let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(filename))
    }
}
