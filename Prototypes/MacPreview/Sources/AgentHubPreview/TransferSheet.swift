import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import DemoModel
import RequestCore

/// A small, plain-text QR code. Four white modules surround each edge, even
/// in dark mode. The code contains no link or automatic action.
enum ProjectCode {
    struct Render:Sendable {
        let image:CGImage
        let pointSize:CGFloat
    }

    static func make(_ text:String,side:CGFloat = 272) -> Render? {
        guard (try? ProjectNames.readCode(text,existing:[])) != nil else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let bounds = output.extent.insetBy(dx:-4,dy:-4)
        let paper = CIImage(color:.white).cropped(to:bounds)
        let code = output.composited(over:paper)
        let scale = max(1,floor(min(side,272) / bounds.width))
        let large = code.transformed(by:CGAffineTransform(scaleX:scale * 2,y:scale * 2))
        let context = CIContext(options:[.useSoftwareRenderer:true,.cacheIntermediates:false])
        guard let image = context.createCGImage(large,from:large.extent) else { return nil }
        return Render(image:image,pointSize:scale * bounds.width)
    }
}

extension Studio {
    var canChooseNames:Bool {
        gate.phase == .open && !launch.entries.isEmpty && !launch.busy && !launch.loading && !launch.accounts.working
    }

    func showNames() {
        guard canChooseNames else { return }
        if let sheet, sheet.id != Dialog.commands.id { return }
        present(.projectNames(ProjectTransfer(items:launch.entries,samples:launch.usingExamples,revision:launch.draftRevision)))
    }

    func canReveal(_ source:ProjectTransfer) -> Bool {
        guard canChooseNames, source.revision == launch.draftRevision, case .projectNames(let current) = sheet, current.id == source.id else { return false }
        return source.matches(launch.entries,samples:launch.usingExamples)
    }

    @discardableResult
    func copyTitles(_ review:ProjectTransfer.Review,from source:ProjectTransfer,selection:Set<Int>) -> Bool {
        guard canReveal(source), source.accepts(review,selection:selection) else { return false }
        #if PREVIEW_QA
        let board = NSPasteboard(name:.init("local.agenthub.tests.names"))
        #else
        let board = NSPasteboard.general
        #endif
        board.prepareForNewContents(with:.currentHostOnly)
        return board.setString(review.text,forType:.string)
    }
}

struct TransferSheet:View {
    let studio:Studio
    let source:ProjectTransfer
    @ViewState private var selection = Set<Int>()
    @ViewState private var filter = ""
    @ViewState private var review:ProjectTransfer.Review?
    @ViewState private var message:String?
    @ViewState private var showCode = false

    private var panelHeight:CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 700
        let window = (NSApp.mainWindow ?? NSApp.windows.first(where:{ $0.isVisible && $0.canBecomeMain }))?.contentView?.bounds.height ?? 700
        return max(452,min(570,screen - 130,window - 84))
    }
    private var visible:[ProjectTransfer.Item] {
        let terms = filter.split(whereSeparator:\.isWhitespace)
        return source.rows.filter { item in
            terms.allSatisfy { item.title.localizedStandardContains(String($0)) }
        }
    }

    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:13) {
                Glyph(name:"iphone",tone:"jade",side:36)
                VStack(alignment:.leading,spacing:4) {
                    Text(review == nil ? "Choose project names" : "Review project names")
                        .font(.system(size:19,weight:.bold))
                    Text(source.samples ? "Sample list · Names only" : "From this Mac · Names only")
                        .font(.system(size:13)).foregroundStyle(Color.sub)
                }
                Spacer()
                ActionButton(title:"Done",compact:true) { studio.sheet = nil }
                    .accessibilityIdentifier("names.done")
            }.padding(.horizontal,22).padding(.vertical,16)
            Hairline()
            if !studio.canReveal(source) {
                VStack(spacing:10) {
                    Image(systemName:"lock.fill").foregroundStyle(Color.sub)
                    Text("The workspace changed. Close this window and choose the names again.")
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if let review {
                checked(review)
            } else {
                choose
            }
        }.frame(width:656,height:panelHeight).background(Color.canvas)
            .foregroundStyle(Color.ink).privacySensitive()
            .onExitCommand { studio.sheet = nil }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.willResignActiveNotification)) { _ in
                if review != nil { reset("The preview was hidden when you left the app.") }
            }
    }

    private func reset(_ note:String? = nil) {
        showCode = false
        review = nil
        message = note
    }

    private var choose:some View {
        let matches = visible
        let allowed = Set(matches.filter(\.supported).map(\.id))
        let all = !allowed.isEmpty && allowed.isSubset(of:selection)
        return VStack(alignment:.leading,spacing:12) {
            Text("Recreate your list on iPhone or iPad without sharing paths, chat links, account labels or drafts.")
                .font(.system(size:13)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:12) {
                HStack(spacing:8) {
                    Image(systemName:"magnifyingglass").foregroundStyle(Color.sub)
                    TextField("Find a project",text:$filter).textFieldStyle(.plain)
                        .accessibilityIdentifier("names.search")
                        .onChange(of:filter) { _,value in if value.count > 100 { filter = String(value.prefix(100)) } }
                    if !filter.isEmpty {
                        Button { filter = "" } label:{ Image(systemName:"xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }.padding(.horizontal,11).frame(height:34)
                    .background(Color.insetField,in:RoundedRectangle(cornerRadius:10))
                Button(all ? "Deselect shown" : "Select shown") {
                    message = nil
                    if all { selection.subtract(allowed) }
                    else { selection.formUnion(allowed) }
                }.disabled(allowed.isEmpty || (!all && selection.union(allowed).count > ProjectNames.limit))
                    .accessibilityIdentifier("names.all")
            }
            ScrollView {
                LazyVStack(spacing:4) {
                    if matches.isEmpty {
                        Text("No matching projects").foregroundStyle(Color.sub).padding(32)
                    }
                    ForEach(matches) { row in nameButton(row) }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            Hairline()
            HStack(spacing:12) {
                Text(message ?? "\(selection.count) selected · Up to \(ProjectNames.limit) at a time")
                    .font(.system(size:13)).foregroundStyle(Color.sub)
                    .fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
                ActionButton(title:"Review names",icon:"list.bullet",primary:true) {
                    guard studio.canReveal(source) else { return }
                    do throws(ProjectTransfer.Issue) {
                        review = try source.review(selection)
                        message = nil
                    } catch { message = error.message }
                }.disabled(selection.isEmpty).accessibilityIdentifier("names.review")
            }
        }.padding(.horizontal,22).padding(.vertical,17)
    }

    private func nameButton(_ item:ProjectTransfer.Item) -> some View {
        let on = selection.contains(item.id)
        return Button {
            message = nil
            if on { selection.remove(item.id) }
            else if selection.count < ProjectNames.limit { selection.insert(item.id) }
            else { message = "Choose up to \(ProjectNames.limit) projects." }
        } label:{
            HStack(spacing:11) {
                Image(systemName:on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size:16)).foregroundStyle(on ? Color.sea : Color.sub)
                Text(verbatim:item.title).font(.system(size:14,weight:.medium))
                    .fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.leading)
                Spacer(minLength:4)
                if !item.supported { Text("Needs a simpler name").font(.caption).foregroundStyle(Color.sub) }
            }.padding(.horizontal,12).padding(.vertical,7).frame(minHeight:39).contentShape(Rectangle())
                .background(on ? Color.pickedSoft : Color.clear,in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain).disabled(!item.supported).accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("names.row.\(item.id)")
    }

    private func checked(_ ticket:ProjectTransfer.Review) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:16) {
                VStack(alignment:.leading,spacing:9) {
                    Text(ticket.names.count == 1 ? "1 project" : "\(ticket.names.count) projects")
                        .font(.system(size:15,weight:.semibold))
                    ScrollView {
                        VStack(alignment:.leading,spacing:8) {
                            ForEach(Array(ticket.names.enumerated()),id:\.offset) { i,name in
                                HStack(alignment:.firstTextBaseline,spacing:10) {
                                    Text("\(i+1)").monospacedDigit().foregroundStyle(Color.sub).frame(width:22,alignment:.trailing)
                                    Text(verbatim:name).fixedSize(horizontal:false,vertical:true)
                                    Spacer(minLength:0)
                                }.font(.system(size:13.5))
                            }
                        }.padding(.vertical,7)
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                Hairline(vertical:true)
                Group {
                    if showCode, let code = ticket.code {
                        VStack(spacing:8) {
                            Text("Add projects → Scan from Mac")
                                .font(.system(size:14,weight:.semibold))
                            NameCodeView(text:code,side:min(272,panelHeight - 245))
                            Text("Check the names on your device before adding them.")
                                .font(.system(size:12.5)).foregroundStyle(Color.sub)
                                .fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.center)
                        }
                    } else {
                        VStack(alignment:.leading,spacing:12) {
                            Text("On iPhone or iPad").font(.system(size:16,weight:.semibold))
                            Text("Open AgentHub and tap Add projects. Type or paste these names, one per line.")
                            if ticket.code == nil {
                                Text("This list is too long for one QR code. Choose fewer names or copy the full list on this Mac.")
                            } else {
                                Text("Or choose Show QR code here, then Scan from Mac on your device. Anyone who sees the code can read the names. It can’t pair devices or open files.")
                            }
                            Text("Copy names replaces this Mac’s clipboard.").font(.system(size:12.5))
                        }.font(.system(size:13.5)).lineSpacing(2).foregroundStyle(Color.sub)
                            .fixedSize(horizontal:false,vertical:true)
                    }
                }.frame(width:286)
            }.frame(maxHeight:.infinity)
            Text(message ?? (showCode ? "The code hides in 90 seconds or when you leave the app." :
                "Check every name. Your phone will start with empty drafts."))
                .font(.system(size:13)).foregroundStyle(Color.sub)
            Hairline()
            HStack(spacing:10) {
                ActionButton(title:"Back",icon:"chevron.left") { reset() }.accessibilityIdentifier("names.back")
                Spacer()
                ActionButton(title:"Copy names",icon:"doc.on.doc",primary:ticket.code == nil) {
                    guard review?.id == ticket.id else { return }
                    message = studio.copyTitles(ticket,from:source,selection:selection)
                        ? "Names copied on this Mac." : "Couldn’t copy. Check your selection and try again."
                }.accessibilityIdentifier("names.copy")
                if ticket.code != nil {
                    ActionButton(title:showCode ? "Hide code" : "Show QR code",icon:"qrcode",primary:true) {
                        guard review?.id == ticket.id, studio.canReveal(source),
                              source.accepts(ticket,selection:selection) else { return }
                        message = nil
                        showCode.toggle()
                    }.accessibilityIdentifier("names.code")
                }
            }
        }.padding(.horizontal,22).padding(.vertical,16)
        .task(id:showCode) {
            guard showCode else { return }
            do { try await Task.sleep(for:.seconds(90)) } catch { return }
            if review?.id == ticket.id && showCode { reset("The preview was hidden after 90 seconds.") }
        }
    }
}

private struct NameCodeView:View {
    let text:String
    let side:CGFloat
    @ViewState private var rendered:ProjectCode.Render?
    @ViewState private var failed = false

    var body:some View {
        Group {
            if let rendered {
                Image(decorative:rendered.image,scale:2).interpolation(.none)
                    .frame(width:rendered.pointSize,height:rendered.pointSize)
                    .accessibilityHidden(true)
            } else if failed {
                Text("Couldn’t draw this code. You can still copy the names or type them on your phone.")
                    .foregroundStyle(Color.sub)
            } else {
                ProgressView("Preparing code…").controlSize(.small)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(failed ? "Code unavailable" : "Project names only. The complete list appears beside this code.")
        .task(id:text) {
            let content = text
            let size = side
            let image = await Task.detached(priority:.utility) { ProjectCode.make(content,side:size) }.value
            guard !Task.isCancelled else { return }
            rendered = image
            failed = image == nil
        }
    }
}
