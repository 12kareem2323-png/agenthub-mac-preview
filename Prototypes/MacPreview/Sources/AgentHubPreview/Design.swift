import SwiftUI
import AppKit
import DemoModel

// Use the State property wrapper on SDKs where the optional State macro plug-in is absent.
typealias ViewState<Value> = SwiftUI.State<Value>

extension Color {
    static func rgb(_ value: Int) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 255)/255,
              green: Double((value >> 8) & 255)/255, blue: Double(value & 255)/255, opacity: 1)
    }

    static func pair(_ day: Int, _ night: Int) -> Color {
        func native(_ value: Int) -> NSColor {
            NSColor(srgbRed: CGFloat((value >> 16) & 255)/255,
                    green: CGFloat((value >> 8) & 255)/255, blue: CGFloat(value & 255)/255, alpha: 1)
        }
        let d = native(day), n = native(night)
        return Color(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? n : d
        })
    }

    static let surface = Color.pair(0xFFFFFF, 0x1A1D21)
    static let canvas = Color.pair(0xFAFAFC, 0x14171A)
    static let rail = Color.pair(0xF1F3F5, 0x202329)
    static let insetField = Color.pair(0xF4F6F8, 0x242830)
    static let ink = Color.pair(0x19242D, 0xF4F7FC)
    static let sub = Color.pair(0x5B6874, 0xAEB8C4)
    static let quiet = Color.pair(0x636E79, 0x9FAEBB)
    static let stroke = Color.pair(0xDFE4E9, 0x353B44)
    static let sea = Color.pair(0x006C61, 0x62E1C5)
    static let actionFill = Color.pair(0x007869, 0x0F7A6D)
    static let brand = Color.pair(0x007869, 0x188D7D)
    static let picked = Color.pair(0xE0F1EC, 0x173D37)
    static let pickedSoft = Color.pair(0xEDF8F5, 0x173630)
    static let selectedLine = Color.pair(0x9BCDC2, 0x256E62)
    static let warn = Color.pair(0x925306, 0xF7BE65)
    static let warnSoft = Color.pair(0xFFF5E4, 0x3F3021)
    static let removed = Color.pair(0xA53342, 0xFF9BA3)
    static let removedSoft = Color.pair(0xFEF0F1, 0x3E242E)

    static func tone(_ key: String) -> Color {
        switch key {
        case "ocean": .rgb(0x2879DC)
        case "amber": .rgb(0xDC832D)
        case "rose": .rgb(0xCE527A)
        case "jade": .rgb(0x138D76)
        case "violet": .rgb(0x8258CF)
        case "indigo": .rgb(0x566DDD)
        case "slate": .rgb(0x536576)
        default: .brand
        }
    }
}

struct Mark: View {
    var side: CGFloat = 35
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [.rgb(0x164B4D), .rgb(0x08282F)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Canvas { context, size in
                let points = [(0.29,0.32),(0.71,0.32),(0.50,0.72)]
                    .map { CGPoint(x: $0.0 * size.width, y: $0.1 * size.height) }
                var lines = Path()
                for point in points {
                    lines.move(to: CGPoint(x: size.width/2, y: size.height * 0.49))
                    lines.addLine(to: point)
                }
                context.stroke(lines, with: .color(.rgb(0xB0F8E0)), style: .init(lineWidth: side*0.077, lineCap: .round))
                for (i, point) in points.enumerated() {
                    let r = side * 0.1
                    let orb = Path(ellipseIn: CGRect(x: point.x-r,y: point.y-r,width: r*2,height: r*2))
                    context.fill(orb, with: .color(i == 2 ? .rgb(0x51DBB7) : .white))
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

struct Glyph: View {
    let name: String
    var tone: String = "jade"
    var side: CGFloat = 34
    var body: some View {
        let tint = Color.tone(tone)
        let shape = RoundedRectangle(cornerRadius: side * 0.26, style: .continuous)
        ZStack {
            shape.fill(tint)
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.24), .clear, .black.opacity(0.11)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(.black.opacity(0.06), lineWidth: 0.8)
            Image(systemName: NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? "square.stack" : name)
                .font(.system(size: side * 0.48, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
        }
        .frame(width: side, height: side)
        .shadow(color: tint.opacity(0.10), radius: 2, y: 1)
        .accessibilityHidden(true)
    }
}

struct AgentDot: View {
    let id: String
    var side: CGFloat = 19
    var tint: Color {
        switch id {
        case "codex": .pair(0x1D252C,0xE0E8F0)
        case "claude-code","claude-desktop": .pair(0xC46036,0xEE986F)
        case "gemini-cli": .pair(0x346AD8,0x79A4FE)
        case "cursor": .pair(0x464958,0xAFBDD6)
        default: .pair(0x7053C3,0xBAA1FF)
        }
    }
    var symbol: String {
        switch id {
        case "codex": "terminal.fill"
        case "claude-code": "asterisk"
        case "claude-desktop": "macwindow"
        case "gemini-cli": "sparkle"
        case "cursor": "cube.fill"
        default: "triangle"
        }
    }
    var body: some View {
        Image(systemName: symbol).font(.system(size: side * 0.8, weight: .semibold))
            .foregroundStyle(tint).frame(width: side, height: side).accessibilityHidden(true)
    }
}

struct MiniTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title.uppercased()).font(.system(size: 10.6,weight: .semibold))
            .tracking(0.65).foregroundStyle(Color.quiet).lineLimit(1)
    }
}

struct Pill: View {
    let title: String
    var symbol: String?
    var foreground: Color = .sub
    var background: Color = .insetField
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10.5, weight: .medium)) }
            Text(title).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(background, in: Capsule())
        .fixedSize()
    }
}

struct ActionStyle: ButtonStyle {
    var primary = false
    var compact = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: .medium))
            .foregroundStyle(primary ? Color.white : .ink)
            .padding(.horizontal, compact ? 10 : 13).frame(height: compact ? 28 : 33)
            .background(primary ? Color.actionFill : Color.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(primary ? .clear : Color.stroke, lineWidth: 1))
            .shadow(color: .black.opacity(primary ? 0.07 : 0.035), radius: 1.5, y: 1)
            .opacity(enabled ? (configuration.isPressed ? 0.66 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

struct ActionButton: View {
    let title: String
    var icon: String? = nil
    var primary = false
    var compact = false
    var titleWidth: CGFloat? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 12.5, weight: .medium)) }
                Text(title).lineLimit(1)
            }.frame(width: titleWidth)
        }
        .buttonStyle(ActionStyle(primary: primary, compact: compact))
        .accessibilityLabel(title)
    }
}

struct TinyButton: View {
    let icon: String
    let label: String
    var size: CGFloat = 15
    let action: () -> Void
    @ViewState private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .medium))
                .foregroundStyle(Color.sub).frame(width: 29, height: 28)
                .background(hovering ? Color.primary.opacity(0.065) : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).help(label)
        .onHover { hovering = $0 }
    }
}

struct Notice: View {
    let title: String
    var text: String
    var symbol = "info.circle"
    var warning = false
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                .foregroundStyle(warning ? Color.warn : .sea).frame(width: 18)
            VStack(alignment: .leading,spacing: 4) {
                Text(title).font(.system(size: 13,weight: .semibold)).foregroundStyle(Color.ink)
                Text(text).font(.system(size: 12.4)).foregroundStyle(Color.sub).lineSpacing(2)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(13)
        .background(warning ? Color.warnSoft : .pickedSoft, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct EmptyPane: View {
    var icon: String
    var title: String
    var detail: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 30,weight: .light)).foregroundStyle(Color.sea)
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ink)
            Text(detail).font(.system(size: 13)).foregroundStyle(Color.sub)
                .lineSpacing(2).multilineTextAlignment(.center).frame(maxWidth: 300)
        }.padding(22).frame(maxWidth: .infinity,maxHeight: .infinity)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.stroke, lineWidth: 1))
    }
}

struct Hairline: View {
    var vertical = false
    var body: some View {
        Rectangle().fill(Color.stroke).frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}

struct SearchBox: View {
    @Binding var text: String
    let prompt: String
    var tick = 0
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12.5)).foregroundStyle(Color.sub)
            TextField(prompt, text: $text).textFieldStyle(.plain).font(.system(size: 13))
                .focused($focused).accessibilityLabel(prompt)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.sub)
                }.buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .frame(height: 32).padding(.horizontal, 10)
        .background(Color.insetField, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(focused ? Color.brand : .clear, lineWidth: 1.4))
        .onChange(of: tick) { if tick > 0 { focused = true } }
    }
}

struct SelectRow<Content: View>: View {
    let chosen: Bool
    var action: () -> Void
    @ViewBuilder let content: Content
    @ViewState private var hover = false
    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, 11).padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(chosen ? Color.pickedSoft : (hover ? .insetField : .clear),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(chosen ? Color.selectedLine : .clear, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .onHover { hover = $0 }
    }
}

struct SectionHeader: View {
    var title: String
    var detail: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 23, weight: .bold)).foregroundStyle(Color.ink)
            if !detail.isEmpty {
                Text(detail).font(.system(size: 13)).foregroundStyle(Color.sub).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
