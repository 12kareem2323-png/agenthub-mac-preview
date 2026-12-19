// Adapted from loocor/codmate, views/SessionNavigationView.swift at 2091c39609db97f6779030d014d0c60b5e4ee571.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Adapted from loocor/codmate, views/Content/ContentView.swift at 2091c39609db97f6779030d014d0c60b5e4ee571.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Adapted from loocor/codmate, views/Content/ContentView+Detail.swift at 2091c39609db97f6779030d014d0c60b5e4ee571.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Updated on 19 December to preserve search and show per-filter draft totals.
// Changed project scopes, controls and detail layout. No terminal or session discovery.
import SwiftUI
import DemoModel
#if os(macOS)
import AppKit
#endif

struct SessionNavigationView<ProjectsContent: View>: View {
    @Bindable var launch:Launchpad
    let focusTick:Int
    let requestNewProject:() -> Void
    let endExamples:() -> Void
    let restore:() -> Void
    let review:() -> Void
    @ViewBuilder var projectsContent: () -> ProjectsContent

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text(launch.usingExamples ? "Samples" : "Projects")
                        .font(.system(size:18.5,weight:.bold))
                    Spacer(minLength:4)
                    if let last = launch.lastProject {
                        TinyButton(icon:"arrow.uturn.backward",label:"Back to " + last.label + " (⌘J)",size:14) {
                            launch.jumpBack()
                        }.accessibilityIdentifier("projects.jump")
                    }
                    if launch.usingExamples {
                        ActionButton(title:"Done",compact:true,action:endExamples)
                    } else {
                        Button(action:requestNewProject) { Image(systemName:"plus") }
                            .buttonStyle(.bordered).controlSize(.small)
                            .help("New project (⌘N)").accessibilityLabel("New project").disabled(!launch.maySave)
                    }
                }.frame(height:37)
                ToolbarSearchField(placeholder:launch.usingExamples ? "Search samples" : "Project or account",text:$launch.filter,onFocusChange:{ _ in },
                    onSubmit:{ if let first = launch.visible.first { launch.selection = first.id } },focusTick:focusTick,
                    onCancel:{ launch.resetFilters() })
                    .frame(height:30)
                if !launch.usingExamples {
                    Picker("Filter projects",selection:$launch.scope) {
                        ForEach(ProjectSource.allCases) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).controlSize(.small)
                }
                HStack(spacing:4) {
                    scopeAllRow(title:"List",isSelected:!launch.draftsOnly,icon:"rectangle.stack",
                                count:(launch.matching.count,launch.entries.count)) {
                        launch.draftsOnly = false
                    }
                    scopeAllRow(title:"Drafts",isSelected:launch.draftsOnly,icon:"square.and.pencil",
                                count:(launch.filteredDraftCount,launch.draftCount)) {
                        launch.draftsOnly = true
                    }
                }
            }.padding(.horizontal,13).padding(.top,10).padding(.bottom,9)
            projectsContent().frame(maxHeight:.infinity)
            Divider()
            HStack(spacing:8) {
                if launch.usingExamples {
                    Label("Practice only",systemImage:"square.stack.3d.up")
                        .font(.system(size:12.5)).foregroundStyle(Color.sub)
                        .help("Choose Done to leave samples and clear the practice drafts.")
                } else {
                    if !launch.offered.isEmpty {
                        ActionButton(title:"Review list",icon:"list.bullet",compact:true,action:review)
                    } else {
                        Label("Saved here",systemImage:"lock").font(.system(size:12)).foregroundStyle(Color.sub)
                    }
                    Spacer(minLength:0)
                    if launch.snapshot.previous != nil {
                        TinyButton(icon:"arrow.uturn.backward",label:"Review previous shortcut list",action:restore)
                    }
                }
            }.padding(.horizontal,15).frame(height:53)
        }.frame(idealWidth:260)
    }

    private func scopeAllRow(
        title: String,
        isSelected: Bool,
        icon: String,
        count: (visible: Int, total: Int)? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action:action) {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .foregroundStyle(isSelected ? Color.sea : Color.sub)
                .font(.system(size:12,weight:.medium))
            Text(title)
                .font(.system(size:12.5,weight:isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.sea : Color.ink)
            Spacer(minLength: 0)
            if let pair = count {
                Text(String(pair.visible))
                    .help("\(pair.visible) matching of \(pair.total) total")
                    .font(.system(size:12,weight:.medium).monospacedDigit())
                    .foregroundStyle(isSelected ? Color.sea : Color.sub)
            }
        }
        .frame(height: 16)
        .padding(8)
        .background(isSelected ? Color.picked : Color.insetField)
        .cornerRadius(8)
        .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(isSelected ? .isSelected : [])
    }

}

struct DetailFocusButton:View {
    @Bindable var launch:Launchpad
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body:some View {
        let isBothHidden = launch.focusDetail
        let caption = isBothHidden ? "Restore project list" : "Focus on this project"
        Button {
            withAnimation(reduce ? nil : .easeInOut(duration:0.15)) {
                launch.focusDetail.toggle()
            }
        } label:{
            Image(systemName:isBothHidden ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .imageScale(.medium).frame(width:29,height:28).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(Color.sub).help(caption + " (⇧⌘F)")
            .accessibilityLabel(caption).keyboardShortcut("f",modifiers:[.shift,.command])
    }
}

struct ProjectDetailColumn<Bar:View,Content:View>:View {
    @ViewBuilder let detailActionBar:() -> Bar
    @ViewBuilder let mainDetailContent:() -> Content
    var body:some View {
        VStack(spacing:0) {
            detailActionBar().padding(.horizontal,20).padding(.vertical,14)
            Divider()
            mainDetailContent().frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(minWidth:410)
    }
}

/// Highlight matches without losing Unicode grapheme boundaries.
func highlightedText(_ text:String,query:String) -> Text {
    guard !query.isEmpty else { return Text(verbatim:text) }
    var result = AttributedString(text)
    var searchStart = text.startIndex
    let end = text.endIndex
    while searchStart < end,
      let r = text.range(of:query,options:[.caseInsensitive,.diacriticInsensitive],range:searchStart..<end),
      r.upperBound > searchStart {
        if let start = AttributedString.Index(r.lowerBound,within:result),
           let last = AttributedString.Index(r.upperBound,within:result) {
            result[start..<last].backgroundColor = Color.selectedLine.opacity(0.55)
        }
        searchStart = r.upperBound
    }
    return Text(result)
}
