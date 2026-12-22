import SwiftUI
import DemoModel

struct RemoteScreen: View {
    @Bindable var studio: Studio
    @ViewState private var tablet = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                HStack(alignment:.top) {
                    SectionHeader(title:"Remote access",detail:"Leave your projects on the Mac and continue in ChatGPT.")
                    Picker("Device",selection:$tablet) {
                        Text("iPhone").tag(false)
                        Text("iPad").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:155)
                }
                Card {
                    VStack(alignment:.leading,spacing:17) {
                        step("1","Set up this Mac","Open ChatGPT settings, go to Connections, then Control this Mac. Choose Set up or Add and finish the account checks.")
                        step("2",tablet ? "Check your iPad" : "Pair your iPhone",
                             tablet ? "Look for Codex or Remote in ChatGPT on iPad. If available, pair it separately using the same account and workspace. If it’s missing, use your paired phone." :
                             "Scan the pairing code shown by ChatGPT on this Mac. Finish pairing in ChatGPT using the same account and workspace. Keep the code private.")
                        step("3","Try it before leaving","Switch your phone to mobile data. In Codex or Remote, select this Mac, check the project and ask a question. Review each request before approving edits.")
                        Hairline()
                        HStack(spacing:12) {
                            ActionButton(title:"Open ChatGPT settings",icon:"gearshape",primary:true) {
                                studio.openCodex(.connections)
                            }.disabled(studio.launch.busy)
                            ActionButton(title:"Preview companion",icon:"iphone") { studio.sheet = .companion }
                        }
                    }.padding(20)
                }
                TimerCard(timer:studio.launch.timer)
                Notice(title:"Before you go",text:"Leave your Mac awake, online, signed in and plugged in. Keep the lid open or use a supported external display setup. The timer won’t wake a sleeping Mac. Manage or revoke paired devices in ChatGPT.",symbol:"power")
                Card {
                    HStack(alignment:.top,spacing:15) {
                        Glyph(name:"square.and.pencil",tone:"jade",side:38)
                        VStack(alignment:.leading,spacing:6) {
                            Text(tablet ? "Write a request on iPad" : "Write a request on iPhone")
                                .font(.system(size:15,weight:.semibold))
                            Text("In AgentHub, tap Add projects. Choose Scan from Mac or enter names yourself. Each project and account has a separate draft. Review your request before you paste it into ChatGPT.")
                                .font(.system(size:13.4)).lineSpacing(2).foregroundStyle(Color.sub)
                                .fixedSize(horizontal:false,vertical:true)
                            if studio.canChooseNames {
                                ActionButton(title:"Choose project names",icon:"qrcode",compact:true) { studio.showNames() }
                                    .accessibilityIdentifier("remote.names")
                                Text("The list contains names only. Pairing happens separately in ChatGPT.")
                                    .font(.system(size:12.5)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                            }
                        }
                    }.padding(18).frame(maxWidth:.infinity,alignment:.leading)
                }
                Text("ChatGPT handles live project access and may process prompts and file content under your account settings. Signing in to AgentHub doesn’t pair your devices. Team inbox uses sample requests.")
                    .font(.system(size:12.6)).lineSpacing(2).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            }.padding(25).frame(maxWidth:870).frame(maxWidth:.infinity)
        }
    }

    private func step(_ number:String,_ name:String,_ text:String) -> some View {
        HStack(alignment:.top,spacing:14) {
            Text(number).font(.system(size:14, weight:.semibold)).foregroundStyle(Color.sea)
                .frame(width:29,height:29).background(Color.picked,in:Circle()).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:5) {
                Text(name).font(.system(size:15,weight:.semibold))
                Text(text).font(.system(size:13.4)).lineSpacing(2).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            }
        }.accessibilityElement(children:.combine)
    }
}

private struct TimerCard: View {
    @Bindable var timer: AwakeTimer
    var body: some View {
        Card {
            VStack(alignment:.leading,spacing:13) {
                HStack(spacing:9) {
                    Image(systemName:"timer").font(.system(size:16)).foregroundStyle(Color.sea)
                    Text("Keep this Mac awake").font(.system(size:16,weight:.semibold))
                    Spacer()
                    Pill(title:timer.active ? "Timer on" : "Off",foreground:timer.active ? .sea : .sub,
                         background:timer.active ? .picked : .insetField)
                }
                Text("This pauses idle sleep while AgentHub is open. The screen can turn off. Using the timer on battery uses more power.")
                    .font(.system(size:13)).lineSpacing(2).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                if let until=timer.end {
                    HStack {
                        Text("Until " + until.formatted(date:.omitted,time:.shortened)).font(.system(size:14,weight:.medium))
                        Spacer()
                        ActionButton(title:"Stop timer",icon:"stop.circle") { timer.stop() }
                    }
                } else {
                    HStack {
                        Picker("Duration",selection:$timer.selected) {
                            Text("30 min").tag(30)
                            Text("1 hour").tag(60)
                            Text("2 hours").tag(120)
                            Text("4 hours").tag(240)
                        }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:320)
                        Spacer()
                        ActionButton(title:"Start timer",icon:"timer") { timer.start() }
                    }
                }
                if let warning=timer.error {
                    Text(warning).font(.system(size:12.5)).foregroundStyle(Color.warn)
                }
            }.padding(20)
        }
    }
}
