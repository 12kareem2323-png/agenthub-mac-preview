#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers
import UIKit
#if SWIFT_PACKAGE
import RequestCore
#endif

@MainActor enum RequestClipboard {
    /// Called by the active app only after a fresh human review. No pasteboard
    /// content is read by the app, including the previous item.
    static func put(_ text:String,on board:UIPasteboard) -> Bool {
        let before = board.changeCount
        board.setItems([[UTType.utf8PlainText.identifier:text]],
                       options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(120)])
        return board.changeCount != before
    }
}

private extension RequestIntent {
    var compact:String {
        switch self {
        case .ask: "Ask"
        case .suggest: "Improve"
        case .change: "Change"
        case .review: "Review"
        }
    }
    var purpose:String {
        switch self {
        case .ask: "Get a plain-English explanation with file references."
        case .suggest: "Ask for three ideas and their trade-offs."
        case .change: "Ask for a plan and approval before edits."
        case .review: "Find bugs and privacy issues without editing files."
        }
    }
    var example:String {
        switch self {
        case .ask: "Where is the balance calculated?"
        case .suggest: "Make the home screen easier to read."
        case .change: "Show the available balance first."
        case .review: "Check the latest changes to sign-in."
        }
    }
}

struct RequestPadView:View {
    let model:CompanionModel
    let pad:RequestPad
    let project:ProjectDraftRow
    let showProjects:()->Void
    let write:(String)->Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var typing:Bool
    @ScreenState private var confirmClear = false

    private var title:String {
        if pad.copied { return "Request copied" }
        return pad.review == nil ? "Draft request" : "Review request"
    }
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Text(title).font(.title2.bold()).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label:{
                    Image(systemName:"xmark").font(.body.weight(.semibold))
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("Close request").accessibilityIdentifier("compose.close")
            }.padding(.leading,20).padding(.trailing,8).padding(.vertical,9)
            Divider()
            GeometryReader { space in
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment:.leading,spacing:17) {
                            if pad.copied { success }
                            else {
                                destination
                                if let review = pad.review {
                                    preview(review)
                                    // The clipboard action always follows the full text and
                                    // disclosure, even with large type or a long request.
                                    Spacer(minLength:6)
                                    actions
                                } else { editor }
                            }
                        }.padding(19).frame(minHeight:pad.review == nil ? nil : space.size.height,alignment:.top)
                            .frame(maxWidth:590,alignment:.leading).frame(maxWidth:.infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of:space.size.height) { _,_ in
                        if typing { scroll.scrollTo("detail",anchor:.bottom) }
                    }
                    .onChange(of:typing) { _,active in
                        if active { scroll.scrollTo("detail",anchor:.bottom) }
                    }
                }
            }.id(pad.review?.id.uuidString ?? (pad.copied ? "copied" : "editor"))
            if pad.review == nil {
                Divider()
                actions.padding(.horizontal,16).padding(.vertical,10).frame(maxWidth:590)
                    .frame(maxWidth:.infinity).background(Color.hubCard)
            }
        }.background(Color.hubBase.ignoresSafeArea()).tint(Color.hubAccent)
            .presentationDragIndicator(.visible).privacySensitive()
            .alert("Clear this request?",isPresented:$confirmClear) {
                Button("Clear",role:.destructive) { pad.clear() }
                Button("Keep writing",role:.cancel) {}
            } message:{ Text("Only the request in this project will be cleared.") }
    }

    @ViewBuilder private var destination:some View {
        if pad.review == nil {
            Button {
                typing = false
                showProjects()
            } label:{
                HStack(spacing:11) {
                    if size < .xxLarge {
                        Image(systemName:project.isQuick ? "square.and.pencil" : "folder.fill").font(.title3)
                            .foregroundStyle(Color.hubAccent).frame(minWidth:26).accessibilityHidden(true)
                    }
                    VStack(alignment:.leading,spacing:3) {
                        Text(verbatim:project.title).font(.headline)
                            .fixedSize(horizontal:false,vertical:true)
                        Text(verbatim:model.title(pad.owner) + (size.isAccessibilitySize ? "" : " · On this device"))
                            .font(.subheadline).foregroundStyle(Color.hubSecondary)
                            .fixedSize(horizontal:false,vertical:true)
                    }.multilineTextAlignment(.leading).accessibilityIdentifier("compose.owner")
                    Spacer(minLength:0)
                    if size < .xxLarge { Text("Projects").font(.subheadline.weight(.semibold)).foregroundStyle(Color.hubAccent) }
                    Image(systemName:"chevron.up.chevron.down").font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.hubAccent)
                }.padding(12).frame(maxWidth:.infinity,minHeight:54).contentShape(Rectangle())
                    .background(Color.hubCard,in:RoundedRectangle(cornerRadius:15))
            }.buttonStyle(.plain).accessibilityLabel("Switch projects")
                .accessibilityValue(project.title + ", " + model.title(pad.owner))
                .accessibilityIdentifier("compose.projects")
        } else {
            VStack(alignment:.leading,spacing:5) {
                Label(project.title,systemImage:"folder").font(.headline)
                    .fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("compose.projectName")
                Text(verbatim:model.title(pad.owner) + " · Names stay out of the copied text")
                    .font(.subheadline).fixedSize(horizontal:false,vertical:true)
                    .foregroundStyle(Color.hubSecondary).accessibilityIdentifier("compose.owner")
            }.foregroundStyle(Color.hubAccent)
        }
    }

    private var editor:some View {
        Group {
            VStack(alignment:.leading,spacing:10) {
                Text("What do you need?").font(.headline)
                let columns = size >= .xxLarge ? 1 : 2
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:columns),spacing:8) {
                    ForEach(RequestIntent.allCases) { item in
                        let active = pad.draft.intent == item
                        Button {
                            typing = false
                            pad.choose(item)
                        } label:{
                            HStack(spacing:7) {
                                Image(systemName:item.symbol)
                                Text(item.compact).fontWeight(.semibold)
                                Spacer(minLength:0)
                                if active { Image(systemName:"checkmark.circle.fill").font(.subheadline) }
                            }.font(.subheadline).padding(.horizontal,11).padding(.vertical,9)
                                .frame(maxWidth:.infinity,minHeight:48,alignment:.leading).contentShape(Rectangle())
                                .foregroundStyle(active ? Color.hubAccent : Color.primary)
                                .background(active ? Color.hubAccent.opacity(0.10) : Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(active ? Color.hubAccent : Color.hubRule,lineWidth:active ? 2 : 1))
                        }.buttonStyle(.plain).accessibilityLabel(item.rawValue)
                            .accessibilityIdentifier("compose." + item.compact)
                            .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                Text(pad.draft.intent.purpose).font(.subheadline).foregroundStyle(Color.hubSecondary)
                    .fixedSize(horizontal:false,vertical:true)
            }
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Text("Your request").font(.headline)
                    Spacer()
                    Text("\(pad.draft.detail.count) / 1,000").font(.footnote.monospacedDigit()).foregroundStyle(Color.hubSecondary)
                }
                TextField("Your request",text:Binding(get:{ pad.draft.detail },set:{ pad.update($0) }),
                          prompt:Text(size.isAccessibilitySize ? "Type here" : pad.draft.intent.example).foregroundStyle(Color.hubSecondary),axis:.vertical)
                    .lineLimit(3...6).textFieldStyle(.plain).focused($typing).autocorrectionDisabled()
                    .accessibilityLabel("Your request").accessibilityIdentifier("compose.input")
                    .padding(14).background(Color.hubCard,in:RoundedRectangle(cornerRadius:15))
                    .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(typing ? Color.hubAccent : Color.hubRule,lineWidth:typing ? 2 : 1))
                    .id(pad.fieldID)
                if let rejection = pad.rejection {
                    Text(rejection).foregroundStyle(Color.hubAmber).fixedSize(horizontal:false,vertical:true)
                    Button(pad.draft.detail.isEmpty ? "Try again" : "Keep previous text") {
                        pad.keepPrevious()
                        typing = true
                    }.frame(minHeight:44).accessibilityIdentifier("compose.keep")
                }
            }.padding(.bottom,9).id("detail")
            if pad.failed {
                Text("Couldn’t copy. Your draft is here. Review it to try again.")
                    .foregroundStyle(Color.hubAmber).fixedSize(horizontal:false,vertical:true)
            }
            Label("Leave out passwords and private data. This draft stays in memory until you quit.",systemImage:"lock")
                .font(.footnote).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    @ViewBuilder private func preview(_ ticket:ReviewedRequest) -> some View {
        Text("Text to copy").font(.headline)
        Text(verbatim:ticket.text).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            .padding(16).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:17))
            .accessibilityIdentifier("compose.text")
        Label("Copy replaces this device’s clipboard. Other apps may read it. AgentHub requests expiry after two minutes.",systemImage:"doc.on.clipboard")
            .font(.footnote).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
    }

    private var success:some View {
        VStack(spacing:16) {
            Image(systemName:"checkmark.circle.fill").font(.system(size:54)).foregroundStyle(Color.hubAccent)
                .accessibilityHidden(true)
            Text("Copied on this device").font(.title2.bold()).accessibilityIdentifier("compose.copied")
            Text("Open ChatGPT, check the account and project, then paste within two minutes. You decide when to send.")
                .font(.body).fixedSize(horizontal:false,vertical:true)
            Text(verbatim:"Your draft stays in " + project.title + ".").font(.subheadline).foregroundStyle(Color.hubSecondary)
        }.multilineTextAlignment(.center).padding(24).frame(maxWidth:.infinity)
            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:20))
    }

    @ViewBuilder private var actions:some View {
        if pad.copied {
            HStack(spacing:12) {
                Button("Edit") { pad.edit() }.frame(minWidth:54,minHeight:44)
                Button { dismiss() } label:{ Text("Done").frame(maxWidth:.infinity) }
                    .buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("compose.done")
            }
        } else if let ticket = pad.review {
            HStack(spacing:12) {
                Button("Edit") { pad.edit() }.frame(minWidth:54,minHeight:44).accessibilityIdentifier("compose.edit")
                Button {
                    guard model.requestPad === pad else { return }
                    pad.copy(ticket,account:model.account,using:write)
                } label:{
                    Label("Copy request",systemImage:"doc.on.doc").frame(maxWidth:.infinity)
                }.buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("compose.copy")
            }
        } else {
            HStack(spacing:9) {
                if typing {
                    Button { typing = false } label:{
                        Image(systemName:"keyboard.chevron.compact.down").frame(width:44,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Hide keyboard").accessibilityIdentifier("compose.keyboard")
                } else if !pad.draft.detail.isEmpty {
                    Button { confirmClear = true } label:{
                        Image(systemName:"trash").frame(width:44,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Clear request").accessibilityIdentifier("compose.clear")
                }
                Button {
                    typing = false
                    pad.preview()
                } label:{
                    Label(size.isAccessibilitySize ? "Review" : "Review request",systemImage:"text.badge.checkmark")
                        .frame(maxWidth:.infinity)
                }.buttonStyle(CompanionButtonStyle()).disabled(!pad.ready).accessibilityIdentifier("compose.review")
            }
        }
    }
}
#endif
