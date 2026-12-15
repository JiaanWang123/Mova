import AppKit
let directory = URL(fileURLWithPath:CommandLine.arguments[1])
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = size*scale
        let pixels = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:pixels)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let tile = NSBezierPath(roundedRect:NSRect(x:72,y:72,width:880,height:880),xRadius:210,yRadius:210)
        NSGradient(starting:NSColor(srgbRed:0.09,green:0.14,blue:0.34,alpha:1),
                   ending:NSColor(srgbRed:0.13,green:0.54,blue:0.85,alpha:1))!.draw(in:tile,angle:65)
        tile.addClip()
        for i in 0...2 {
            let y = CGFloat(i)*(-87)
            let path = NSBezierPath()
            path.move(to:NSPoint(x:0,y:340+y))
            path.curve(to:NSPoint(x:550,y:580+y), controlPoint1:NSPoint(x:310,y:290+y),controlPoint2:NSPoint(x:325,y:935+y))
            path.curve(to:NSPoint(x:1024,y:723+y),controlPoint1:NSPoint(x:729,y:306+y),controlPoint2:NSPoint(x:813,y:810+y))
            path.line(to:NSPoint(x:1024,y:0))
            path.line(to:.zero)
            path.close()
            let colors = [(0.62,1.0,0.88),(0.12,0.83,0.79),(0.04,0.28,0.58)]
            let c = colors[i]
            NSColor(srgbRed:c.0,green:c.1,blue:c.2,alpha:1).setFill()
            path.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try pixels.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
