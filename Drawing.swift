import Cocoa
import JavaScriptCore

private func color(_ value: Any) -> NSColor {
    let n = Int((value as! String).dropFirst(),radix:16)!
    return NSColor(srgbRed: CGFloat(n >> 16)/255, green: CGFloat((n>>8)&255)/255,
                   blue: CGFloat(n & 255)/255, alpha: 1)
}
private func num(_ v: Any) -> CGFloat { CGFloat((v as! NSNumber).doubleValue) }

struct Face {
    let size: NSSize
    let background: NSColor
    let ops: [[Any]]

    init(_ data:Snapshot?, at date:Date = Date(), small:Bool = false, large:Bool = false) {
        let ctx = JSContext()!
        ctx.exceptionHandler = { _,error in NSLog("Drawing error: %@",error?.toString() ?? "unknown") }
        let url = Bundle.main.url(forResource:"face",withExtension:"js")!
        ctx.evaluateScript(try! String(contentsOf:url, encoding:.utf8))
        let input = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(data),options:.fragmentsAllowed)
        let result = ctx.objectForKeyedSubscript("fuelFace")!.call(withArguments:[input,date.timeIntervalSince1970,small,large])!
        size = NSSize(width:Int(result.forProperty("width")!.toInt32()),height:Int(result.forProperty("height")!.toInt32()))
        background = color(result.forProperty("bg")!.toString()!)
        ops = result.forProperty("ops")!.toArray() as! [[Any]]
    }
    func draw() {
        NSGraphicsContext.saveGraphicsState()
        let bounds = NSRect(origin:.zero,size:size)
        NSBezierPath(roundedRect:bounds,xRadius:23,yRadius:23).addClip()
        background.setFill()
        bounds.fill()
        for a in ops {
            switch a[0] as! String {
            case "text":
                let text = a[1] as! NSString
                let weight:NSFont.Weight = ["bold":.bold,"semibold":.semibold][a[7] as! String] ?? .medium
                let style = NSMutableParagraphStyle()
                style.alignment = ["right":.right,"center":.center][a[8] as! String] ?? .left
                let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:num(a[5]),weight:weight),
                    .foregroundColor:color(a[6]),.paragraphStyle:style]
                let measure = text.size(withAttributes:attrs)
                if measure.width > num(a[4])+0.5 { NSLog("Text too wide: %@", text) }
                text.draw(in:NSRect(x:num(a[2]),y:num(a[3])-measure.height/2,width:num(a[4]),height:measure.height+1),withAttributes:attrs)
            case "line":
                let path = NSBezierPath()
                path.lineWidth = num(a[2])
                path.lineJoinStyle = .round
                color(a[3]).setStroke()
                for pair in a[1] as! [[NSNumber]] {
                    let p = NSPoint(x:num(pair[0]),y:num(pair[1]))
                    if path.isEmpty { path.move(to:p) } else { path.line(to:p) }
                }
                path.stroke()
            case "dot":
                let r = num(a[3])
                color(a[4]).setFill()
                NSBezierPath(ovalIn:NSRect(x:num(a[1])-r,y:num(a[2])-r,width:2*r,height:2*r)).fill()
            default: break
            }
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}

func render(_ frames:[(Face,CGFloat,CGFloat)], _ width:Int, _ height:Int, _ url:URL) throws {
    let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*2,pixelsHigh:height*2,bitsPerSample:8,
        samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let context = NSGraphicsContext(bitmapImageRep:image)!.cgContext
    context.scaleBy(x:2,y:-2)
    context.translateBy(x:0,y:CGFloat(-height))
    NSGraphicsContext.current = NSGraphicsContext(cgContext:context,flipped:true)
    if width>350 {
        NSColor(srgbRed:0.87,green:0.89,blue:0.92,alpha:1).setFill()
        NSRect(x:0,y:0,width:width,height:height).fill()
    }
    for (face,x,y) in frames {
        context.saveGState()
        context.translateBy(x:x,y:y)
        face.draw()
        context.restoreGState()
    }
    NSGraphicsContext.current = nil
    try image.representation(using:.png,properties:[:])!.write(to:url)
}
