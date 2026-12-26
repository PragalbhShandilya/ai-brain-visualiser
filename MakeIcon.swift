import AppKit
import Foundation

// Original geometry for AI Brain Visualiser; independent of third-party logos.
let canvas: CGFloat = 1024
let white = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
let red = NSColor(srgbRed: 0.77, green: 0.045, blue: 0.13, alpha: 1)
let redLight = NSColor(srgbRed: 0.87, green: 0.13, blue: 0.20, alpha: 1)
func pt(_ x: CGFloat, _ y: CGFloat, _ mirrored: Bool = false) -> NSPoint {
    NSPoint(x: mirrored ? canvas-x : x, y: y)
}
func curve(_ path: NSBezierPath,_ mirrored: Bool,_ x: CGFloat,_ y: CGFloat,_ c1x: CGFloat,_ c1y: CGFloat,_ c2x: CGFloat,_ c2y: CGFloat) {
    path.curve(to:pt(x,y,mirrored),controlPoint1:pt(c1x,c1y,mirrored),controlPoint2:pt(c2x,c2y,mirrored))
}
func stroke(_ path: NSBezierPath, _ width: CGFloat, _ color: NSColor) {
    path.lineWidth=width
    path.lineCapStyle = .round; path.lineJoinStyle = .round
    color.setStroke();path.stroke()
}
func node(_ x:CGFloat,_ y:CGFloat,_ mirrored: Bool,_ radius: CGFloat=20){
    let c=pt(x,y,mirrored)
    red.setFill()
    NSBezierPath(ovalIn:NSRect(x:c.x-radius,y:c.y-radius,width:radius*2,height:radius*2)).fill()
}
func drawBrain(_ mirrored: Bool) {
    // Outline, central fissure, and deliberate lobe turns. Identical widths
    // preserve visual balance and keep the mark legible at menu-icon scales.
    let p=NSBezierPath()
    p.move(to:pt(480,676,mirrored))
    curve(p,mirrored,378,746,480,729,431,766)
    curve(p,mirrored,315,682,339,733,317,704)
    curve(p,mirrored,260,592,271,673,250,632)
    curve(p,mirrored,232,492,232,567,214,532)
    curve(p,mirrored,294,416,241,453,266,423)
    curve(p,mirrored,356,306,285,358,309,322)
    curve(p,mirrored,420,278,374,287,397,272)
    curve(p,mirrored,480,335,454,286,480,304)
    p.line(to:pt(480,676,mirrored))
    stroke(p,31,red)

    // Long, connected circuit traces framed by the lobes; only a few strong nodes.
    let circuit=NSBezierPath()
    circuit.move(to:pt(480,617,mirrored))
    curve(circuit,mirrored,398,587,447,617,420,607)
    curve(circuit,mirrored,345,524,377,566,366,545)
    circuit.move(to:pt(260,592,mirrored))
    curve(circuit,mirrored,323,565,285,592,312,585)
    circuit.line(to:pt(345,524,mirrored))
    curve(circuit,mirrored,391,470,359,509,370,484)
    circuit.line(to:pt(480,470,mirrored))
    circuit.move(to:pt(391,470,mirrored))
    curve(circuit,mirrored,374,394,391,440,374,419)
    circuit.move(to:pt(294,416,mirrored))
    curve(circuit,mirrored,341,394,317,416,329,406)
    circuit.line(to:pt(374,394,mirrored))
    stroke(circuit,27,redLight)
    node(345,524,mirrored,23)
    node(391,470,mirrored,21)
    node(374,394,mirrored,21)
}
func render(size: Int) -> Data {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    bitmap.size=NSSize(width:size,height:size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
    let c=NSGraphicsContext.current!.cgContext
    c.setShouldAntialias(true)
    c.clear(CGRect(x:0,y:0,width:size,height:size))
    let transform=NSAffineTransform()
    transform.scale(by:CGFloat(size)/canvas)
    transform.concat()
    // Apple-style rounded tile with transparent exterior. White fill and
    // barely visible neutral keyline maintain silhouette against white desktop.
    let tile=NSBezierPath(roundedRect:NSRect(x:83,y:83,width:858,height:858),xRadius:188,yRadius:188)
    white.setFill();tile.fill()
    NSColor(srgbRed:0.90,green:0.90,blue:0.91,alpha:1).setStroke()
    tile.lineWidth=2.5;tile.stroke()
    drawBrain(false);drawBrain(true)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using:.png,properties:[:])!
}
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let set=root.appendingPathComponent("AppIcon.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:set,withIntermediateDirectories:true)
for base in [16,32,128,256,512] {
    for scale in [1,2] {
        let name="icon_\(base)x\(base)"+(scale==2 ? "@2x":"")+".png"
        try render(size:base*scale).write(to:set.appendingPathComponent(name))
    }
}
try render(size:1024).write(to:root.appendingPathComponent("AppIcon.png"))
for size in [16,32,64,128] {
    try render(size:size).write(to:root.appendingPathComponent("preview-\(size).png"))
}
