import AppKit

func drawIcon(_ n: Int, _ path: String) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(n)/1024, y: CGFloat(n)/1024)
    func color(_ r: CGFloat,_ g: CGFloat,_ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }
    let tile = NSBezierPath(roundedRect: NSRect(x:100,y:100,width:824,height:824), xRadius:188,yRadius:188)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width:0,height:-16)
    shadow.shadowBlurRadius = 22
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.set()
    color(0.13,0.19,0.65).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors:[color(0.24,0.16,0.77),color(0.11,0.41,0.98),color(0.14,0.81,0.96)])!.draw(in:tile,angle:65)
    let mouse = NSBezierPath(roundedRect:NSRect(x:321,y:211,width:382,height:602),xRadius:191,yRadius:200)
    NSGradient(starting:color(0.81,0.90,1),ending:.white)!.draw(in:mouse,angle:80)
    for y in [422, 565] {
        let arrow = NSBezierPath()
        arrow.move(to:NSPoint(x:410,y:y))
        arrow.line(to:NSPoint(x:512,y:y+94))
        arrow.line(to:NSPoint(x:614,y:y))
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.lineWidth = 52
        color(0.13,0.32,0.89).setStroke()
        arrow.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let suffix = scale == 1 ? "" : "@2x"
        try drawIcon(size*scale, ".build/AppIcon.iconset/icon_\(size)x\(size)\(suffix).png")
    }
}
