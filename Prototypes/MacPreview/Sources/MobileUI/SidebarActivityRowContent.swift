// Adapted from Emanuele-web04/remodex, CodexMobile/CodexMobile/Views/Sidebar/SidebarActivityRowContent.swift at c06dcb16a7059603a41e26a2cb4a81b6d4b5514d.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Project and question status instead of remote worktree or checkout state.
import SwiftUI

struct SidebarActivityRowContent:View {
    let thread:CompanionItem
    let projectLabel:String?
    let hasDraft,answered,selected:Bool
    let owner:String
    let compact:Bool
    let onTap:() -> Void
    @Environment(\.dynamicTypeSize) private var size
    private var accent:Color {
        switch thread.id {
        case "atlas": .hubViolet
        case "beacon": .hubBlue
        default: .hubAccent
        }
    }
    private var status:String {
        if answered { return "Replied" }
        if hasDraft { return "Draft" }
        return thread.kind.rawValue
    }
    var body:some View {
        Button(action:onTap) {
            HStack(alignment:.top,spacing:compact ? 9 : 12) {
                if !size.isAccessibilitySize {
                    Image(systemName:thread.symbol).font(compact ? .callout : .title3).foregroundStyle(accent)
                        .frame(width:compact ? 28 : 39,height:compact ? 28 : 39)
                        .background(accent.opacity(0.105),in:RoundedRectangle(cornerRadius:compact ? 8 : 12))
                        .accessibilityHidden(true)
                }
                VStack(alignment:.leading,spacing:compact ? 3 : 7) {
                    HStack(spacing:6) {
                        Text(projectLabel ?? "Chats").font(.subheadline.weight(.semibold)).foregroundStyle(accent)
                        Spacer(minLength:0)
                        Text(thread.agent).font(.caption).foregroundStyle(Color.hubSecondary)
                    }
                    Text(thread.title).font(compact ? .subheadline.weight(.medium) : .body.weight(.semibold))
                        .fixedSize(horizontal:false,vertical:true)
                    ViewThatFits(in:.horizontal) {
                        HStack(spacing:7) { indicators }.fixedSize(horizontal:true,vertical:false)
                        VStack(alignment:.leading,spacing:5) { indicators }
                    }.font(.caption.weight(.medium))
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            .padding(.horizontal,compact ? 11 : 14).padding(.vertical,compact ? 9 : 15)
            .frame(maxWidth:.infinity,minHeight:48,alignment:.leading)
            .background(selected ? Color.hubAccent.opacity(0.10) : Color.hubCard,in:RoundedRectangle(cornerRadius:17))
            .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(selected ? Color.hubAccent.opacity(0.65) : Color.primary.opacity(0.07)))
            .multilineTextAlignment(.leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children:.combine)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    @ViewBuilder private var indicators:some View {
        if thread.urgent && !answered {
            Label("Urgent",systemImage:"flag.fill").foregroundStyle(Color.hubAmber)
        }
        if thread.kind != .note {
            Label(owner,systemImage:"person").foregroundStyle(Color.hubSecondary)
        }
        if answered || hasDraft {
            Label(status,systemImage:answered ? "checkmark.circle.fill" : "pencil.line").foregroundStyle(Color.hubAccent)
        } else if !thread.urgent {
            Text(status).foregroundStyle(Color.hubSecondary).padding(.horizontal,6).padding(.vertical,2)
                .background(Color.secondary.opacity(0.09),in:Capsule())
        }
    }
}
