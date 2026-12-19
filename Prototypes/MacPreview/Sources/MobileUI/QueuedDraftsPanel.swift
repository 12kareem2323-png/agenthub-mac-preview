// Adapted from Emanuele-web04/remodex, CodexMobile/CodexMobile/Views/Turn/Composer/QueuedDraftsPanel.swift at c06dcb16a7059603a41e26a2cb4a81b6d4b5514d.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Adapted to the active profile only. No steering or sending. Restore opens the matching conversation.
import SwiftUI

struct QueuedStatusCapsule:View {
    let count:Int
    let onTap:() -> Void
    var body:some View {
        Button(action:onTap) {
            HStack(spacing:5) {
                Image(systemName:"square.and.pencil")
                Text("Drafts").font(.callout)
                if count > 0 { Text(String(count)).font(.caption.monospacedDigit().weight(.semibold)) }
            }.frame(minHeight:44).padding(.horizontal,9).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Saved drafts").accessibilityValue(String(count))
    }
}
struct QueuedDraftsPanel:View {
    let drafts:[CompanionItem]
    let onRestore:(String)->Void
    let onRemove:(String)->Void
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            ForEach(drafts) { draft in
                HStack(spacing:6) {
                    Button { onRestore(draft.id) } label:{
                        VStack(alignment:.leading,spacing:6) {
                            Label(draft.project,systemImage:draft.symbol)
                                .foregroundStyle(Color.hubAccent).font(.subheadline.bold())
                            Text(draft.title).font(.body.weight(.medium))
                                .lineLimit(nil).fixedSize(horizontal:false,vertical:true)
                            Label("Continue writing",systemImage:"pencil.line")
                                .font(.footnote).foregroundStyle(Color.hubAccent)
                        }.frame(maxWidth:.infinity,minHeight:48,alignment:.leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).multilineTextAlignment(.leading)
                    .accessibilityLabel("Open draft for " + draft.project + ", " + draft.title)
                    .accessibilityIdentifier("draft.open." + draft.id)
                    Button { onRemove(draft.id) } label:{
                        Image(systemName:"trash").font(.body)
                            .foregroundStyle(Color.hubSecondary)
                            .frame(width:44,height:44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Discard draft for " + draft.project)
                    .accessibilityIdentifier("draft.discard." + draft.id)
                }.padding(.leading,14).padding(.trailing,7).padding(.vertical,13)
                    .background(Color.hubCard,in:RoundedRectangle(cornerRadius:16))
            }
        }
    }
}
