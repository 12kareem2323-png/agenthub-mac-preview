import SwiftUI
typealias ScreenState<Value> = SwiftUI.State<Value>
extension Color {
    private static func adaptable(light:(CGFloat,CGFloat,CGFloat),dark:(CGFloat,CGFloat,CGFloat)) -> Color {
        #if os(iOS)
        Color(uiColor:UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red:c.0,green:c.1,blue:c.2,alpha:1)
        })
        #else
        Color(nsColor:NSColor(name:nil) { appearance in
            let c = appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed:c.0,green:c.1,blue:c.2,alpha:1)
        })
        #endif
    }
    static let hubSecondary = adaptable(light:(0.31,0.36,0.40),dark:(0.72,0.77,0.80))
    static let hubRule = adaptable(light:(0.85,0.88,0.88),dark:(0.24,0.27,0.30))
    static let hubAccent = adaptable(light:(0,0.38,0.34),dark:(0.39,0.88,0.75))
    static let hubAmber = adaptable(light:(0.66,0.30,0.08),dark:(1,0.72,0.43))
    static let hubViolet = adaptable(light:(0.37,0.24,0.67),dark:(0.78,0.70,1))
    static let hubBlue = adaptable(light:(0.08,0.35,0.69),dark:(0.58,0.79,1))
    static let hubButton = Color(red:0.0,green:0.41,blue:0.36)
    static let hubBase = adaptable(light:(0.951,0.969,0.966),dark:(0.085,0.10,0.116))
    static let hubCard = adaptable(light:(1,1,1),dark:(0.12,0.14,0.16))
}

/// The three project nodes match the Mac's sidebar and home screen icon.
struct HubMark:View {
    var body:some View {
        Canvas { canvas,size in
            let points = [CGPoint(x:size.width * 0.29,y:size.height * 0.32),
                          CGPoint(x:size.width * 0.50,y:size.height * 0.72),
                          CGPoint(x:size.width * 0.71,y:size.height * 0.32)]
            var route = Path()
            for point in points {
                route.move(to:CGPoint(x:size.width * 0.5,y:size.height * 0.49))
                route.addLine(to:point)
            }
            canvas.stroke(route,with:.color(Color(red:0.69,green:0.97,blue:0.88)),style:.init(lineWidth:size.width * 0.077,lineCap:.round,lineJoin:.round))
            let d = size.width * 0.20
            for (n,p) in points.enumerated() {
                let dot = Path(ellipseIn:CGRect(x:p.x - d/2,y:p.y - d/2,width:d,height:d))
                canvas.fill(dot,with:.color(n == 1 ? Color(red:0.38,green:0.90,blue:0.75) : .white))
            }
        }
        .background(LinearGradient(colors:[Color(red:0.04,green:0.34,blue:0.31),Color(red:0.035,green:0.16,blue:0.19)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:10,style:.continuous))
        .accessibilityHidden(true)
    }
}

/// Keep the two focal points of the wide Mac illustration in view even
/// on a tall device or in the right-hand column of an iPad.
struct CompanionRidge:View {
    var body:some View {
        GeometryReader { area in
            let width = max(area.size.width, area.size.height * 3.75)
            let height = width / 3.75
            let offset = max(area.size.width - width,min(0,area.size.width * 0.5 - width * 0.77))
            ZStack(alignment:.topLeading) {
                Color(red:0.04,green:0.23,blue:0.24)
                picture.frame(width:width,height:height)
                    .offset(x:offset,y:(area.size.height - height) * 0.5)
            }.frame(width:area.size.width,height:area.size.height,alignment:.topLeading).clipped()
        }.accessibilityHidden(true)
    }
    @ViewBuilder private var picture:some View {
        #if os(macOS)
        if let artwork = NSImage(named:"Ridge") {
            Image(nsImage:artwork).resizable()
        }
        #else
        if let artwork = UIImage(named:"Ridge") {
            Image(uiImage:artwork).resizable()
        }
        #endif
    }
}
