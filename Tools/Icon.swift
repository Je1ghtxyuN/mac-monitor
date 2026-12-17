// Generate every macOS icon size from the same blue pulse mark.
import AppKit

let directory = URL(fileURLWithPath:"build/AppIcon.iconset")
try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
            bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let graphics = NSGraphicsContext(bitmapImageRep:bitmap)!
        NSGraphicsContext.current = graphics
        let context = graphics.cgContext
        context.scaleBy(x:CGFloat(pixels)/1024,y:CGFloat(pixels)/1024)
        let path = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:186,yRadius:186)
        context.saveGState()
        context.setShadow(offset:CGSize(width:0,height:-20),blur:27,color:NSColor.black.withAlphaComponent(0.22).cgColor)
        NSColor.systemBlue.setFill()
        path.fill()
        context.restoreGState()
        let gradient = NSGradient(starting:NSColor(srgbRed:0.15,green:0.40,blue:0.99,alpha:1),
                                  ending:NSColor(srgbRed:0.33,green:0.64,blue:1,alpha:1))!
        gradient.draw(in:path,angle:90)
        let pulse = NSBezierPath()
        pulse.move(to:NSPoint(x:290,y:497))
        for (x,y) in [(409,497),(458,735),(537,298),(603,625),(653,497),(734,497)] {
            pulse.line(to:NSPoint(x:x,y:y))
        }
        pulse.lineWidth = pixels < 64 ? 58 : 48
        pulse.lineCapStyle = .round
        pulse.lineJoinStyle = .round
        NSColor.white.setStroke()
        pulse.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let filename = "icon_\(size)x\(size)\(suffix).png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(filename))
    }
}
