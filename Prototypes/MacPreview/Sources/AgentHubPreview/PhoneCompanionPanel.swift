import SwiftUI
import AppKit
import MobileUI

struct PhoneCompanionPanel:View {
    @Bindable var studio:Studio
    @ViewState private var tablet = false
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Picker("Device size",selection:$tablet) {
                    Text("iPhone").tag(false)
                    Text("iPad").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:156)
                Spacer()
                ActionButton(title:"Close",compact:true) { studio.sheet = nil }.keyboardShortcut(.cancelAction)
            }.padding(13).background(Color.surface)
            Hairline()
            CompanionView(model:studio.companion) {
                (NSApp.delegate as? PreviewDelegate)?.lockWorkspace()
            }.frame(width:tablet ? 814 : 393)
        }.frame(width:tablet ? 814 : 393,height:min(747,(NSScreen.main?.visibleFrame.height ?? 810)-92))
        .background(Color.canvas)
        .modifier(CompanionSheetSize())
        .onDisappear { studio.companion.clearOverlays() }
    }
}

private struct CompanionSheetSize:ViewModifier {
    func body(content:Content) -> some View {
        if #available(macOS 15, *) {
            content.presentationSizing(.fitted)
        } else {
            content.fixedSize()
        }
    }
}
