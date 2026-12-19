import AppKit
import ImageIO
import UniformTypeIdentifiers

// Original artwork drawn directly at the phone asset size.
guard CommandLine.arguments.count == 2 else { exit(64) }
let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func paint(_ side: Int, scale: Int) throws {
    let dim = side * scale
    guard let space = CGColorSpace(name:CGColorSpace.sRGB),
          let output = CGContext(data:nil,width:dim,height:dim,bitsPerComponent:8,bytesPerRow:4*dim,
              space:space,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else { exit(2) }
    let context = NSGraphicsContext(cgContext:output,flipped:false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let canvas = context.cgContext
    let adjust = CGFloat(dim)/1024
    canvas.scaleBy(x: adjust, y: adjust)
    let square = NSRect(x: 0,y: 0,width: 1024,height: 1024)
    let boundary = NSBezierPath(roundedRect: square, xRadius: 0,yRadius: 0)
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
    let url = out.appendingPathComponent("AgentHub.png")
    guard !FileManager.default.fileExists(atPath:url.path), let image = output.makeImage(),
          let sink = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil) else { exit(3) }
    CGImageDestinationAddImage(sink,image,nil)
    guard CGImageDestinationFinalize(sink) else { exit(4) }
}
try paint(1024,scale:1)
