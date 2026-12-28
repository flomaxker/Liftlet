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
    color(0.04,0.07,0.23).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    let ctx = context.cgContext
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    NSGradient(colors: [color(0.19,0.12,0.61), color(0.04,0.066,0.25), color(0.09,0.12,0.41)])!
        .draw(in: tile, angle: -61)
    func glow(_ point: CGPoint, _ radius: CGFloat, _ tint: NSColor) {
        let gradient = NSGradient(starting: tint, ending: tint.withAlphaComponent(0))!
        gradient.draw(fromCenter: point, radius: 0, toCenter: point, radius: radius, options: [])
    }
    glow(CGPoint(x: 810,y: 930), 520, color(0.13,0.45,0.98).withAlphaComponent(0.44))
    let mint = color(0.28,1,0.85)
    for (x,y) in [(CGFloat(480),CGFloat(600)), (700,730)] {
        let tip = CGPoint(x: x, y: y)
        let offset: CGFloat = x == 480 ? -138 : 0
        let trail = NSBezierPath()
        trail.move(to: NSPoint(x: 175+offset, y: 112))
        trail.curve(to: NSPoint(x: x-32, y: y), controlPoint1: NSPoint(x: 355+offset,y: 208),
                    controlPoint2: NSPoint(x: x-60, y: y-213))
        trail.line(to: NSPoint(x: x+32, y: y))
        trail.curve(to: NSPoint(x: 175+offset,y: 112), controlPoint1: NSPoint(x: x+21,y: y-253),
                    controlPoint2: NSPoint(x: 486+offset,y: 143))
        trail.close()
        NSGraphicsContext.saveGraphicsState()
        trail.addClip()
        NSGradient(colors: [color(0.06,0.32,0.99).withAlphaComponent(0),color(0.04,0.62,0.81),mint])!
            .draw(from: NSPoint(x: 298+offset, y: 195), to: tip, options: [.drawsAfterEndingLocation])
        NSGraphicsContext.restoreGraphicsState()
        glow(tip, 215, mint.withAlphaComponent(0.42))
        glow(tip, 95, mint)
        let r: CGFloat = n <= 32 ? 66 : 53
        color(0.68,1,0.93).setFill()
        NSBezierPath(ovalIn: NSRect(x:x-r,y:y-r,width:2*r,height:2*r)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    ctx.addPath(tile.cgPath)
    ctx.setLineWidth(13)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    NSGradient(colors:[color(0.51,0.38,1),color(0.11,0.21,0.58),color(0.16,0.12,0.75)])!
        .draw(in: tile.bounds.insetBy(dx:-10,dy:-10),angle:-72)
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let suffix = scale == 1 ? "" : "@2x"
        try drawIcon(size*scale, ".build/AppIcon.iconset/icon_\(size)x\(size)\(suffix).png")
    }
}
