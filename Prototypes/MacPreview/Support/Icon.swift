import AppKit

// Original artwork drawn directly at each Mac icon size.
guard CommandLine.arguments.count == 2 else { exit(64) }
let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func paint(_ side: Int, scale: Int) throws {
    let dim = side * scale
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: dim,pixelsHigh: dim,
              bitsPerSample: 8,samplesPerPixel: 4,hasAlpha: true,isPlanar: false,
              colorSpaceName: .deviceRGB,bytesPerRow: 0,bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else { exit(2) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let canvas = context.cgContext
    let adjust = CGFloat(dim)/1024
    canvas.scaleBy(x: adjust, y: adjust)
    let square = NSRect(x: 96,y: 96,width: 832,height: 832)
    let boundary = NSBezierPath(roundedRect: square, xRadius: 190,yRadius: 190)
    canvas.saveGState()
    canvas.setShadow(offset: .init(width: 0,height: -14*adjust),blur: 22*adjust,color: NSColor.black.withAlphaComponent(0.28).cgColor)
    NSColor(srgbRed: 0.04,green: 0.17,blue: 0.18,alpha: 1).setFill()
    boundary.fill()
    canvas.restoreGState()
    boundary.addClip()
    NSGradient(colors: [NSColor(srgbRed: 0.08,green: 0.37,blue: 0.35,alpha: 1),
                        NSColor(srgbRed: 0.03,green: 0.16,blue: 0.19,alpha: 1),
                        NSColor(srgbRed: 0.018,green: 0.105,blue: 0.17,alpha: 1)])?
        .draw(in: square, angle: -57)
    let highlight = NSBezierPath(roundedRect: square.insetBy(dx: 5,dy: 5), xRadius: 185,yRadius: 185)
    NSColor.white.withAlphaComponent(0.17).setStroke()
    highlight.lineWidth = 9
    highlight.stroke()
    let nodes = [CGPoint(x: 328,y: 667),CGPoint(x: 696,y: 667),CGPoint(x: 512,y: 321)]
    let center = CGPoint(x: 512,y: 519)
    let path = NSBezierPath()
    for node in nodes {
        path.move(to: center)
        path.line(to: node)
    }
    path.lineCapStyle = .round
    path.lineWidth = 68
    NSColor(srgbRed: 0.65,green: 0.97,blue: 0.86,alpha: 1).setStroke()
    path.stroke()
    for (idx,point) in nodes.enumerated() {
        canvas.saveGState()
        canvas.setShadow(offset: CGSize(width: 0,height: -6*adjust),blur: 10*adjust,color: NSColor.black.withAlphaComponent(0.20).cgColor)
        let disk = NSBezierPath(ovalIn: NSRect(x: point.x-90,y: point.y-90,width: 180,height: 180))
        (idx == 2 ? NSColor(srgbRed: 0.28,green: 0.94,blue: 0.76,alpha: 1) : .white).setFill()
        disk.fill()
        canvas.restoreGState()
    }
    NSGraphicsContext.restoreGraphicsState()
    guard let data = bitmap.representation(using: .png,properties: [:]) else { exit(3) }
    let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
    try data.write(to: out.appendingPathComponent(name),options: .withoutOverwriting)
}
for size in [16,32,128,256,512] {
    for scale in [1,2] { try paint(size,scale: scale) }
}
