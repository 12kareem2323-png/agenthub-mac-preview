import SwiftUI
import DemoModel

private enum DeviceTab: String, CaseIterable {
    case inbox = "Inbox", servers = "Servers", profile = "Profiles", activity = "Activity"
    var icon: String {
        switch self {
        case .inbox: "tray.fill"
        case .servers: "server.rack"
        case .profile: "person.crop.circle"
        case .activity: "clock"
        }
    }
}

struct PhoneScreen: View {
    @Bindable var studio: Studio
    let listWidth: CGFloat
    @ViewState private var tab = DeviceTab.inbox
    private var pending: Int { studio.project.pending }

    var body: some View {
        HStack(spacing: 0) {
            PaneList(width: listWidth, title: "Review examples", subtitle: pending == 0 ? "All questions answered" :
                       "\(pending) awaiting a reply") {
                ForEach(studio.project.questions) { question in
                    SelectRow(chosen: studio.questionID == question.id, action: {
                        tab = .inbox
                        studio.questionID = question.id
                    }) {
                        HStack(alignment: .top, spacing: 10) {
                            Glyph(name: question.symbol, tone: question.tone)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(question.title).font(.system(size: 13.4, weight: .semibold))
                                Text(question.agent).font(.system(size: 11.9)).foregroundStyle(Color.sub)
                                Text(question.answer == nil ? "Waiting" : "Answered")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(question.answer == nil ? Color.warn : Color.sea)
                            }
                        }
                    }
                }
            } footer: {
                StatusLine(title: "No devices connected", symbol: "iphone")
            }
            GeometryReader { frame in
                let inset: CGFloat = frame.size.width < 550 ? 17 : 27
                let tablet = studio.deviceIsTablet
                let high = frame.size.height
                VStack(spacing: 10) {
                    HStack {
                        Text("Device preview").font(.system(size: 17.5, weight: .semibold))
                        Spacer()
                        Picker("Preview device", selection: $studio.deviceIsTablet) {
                            Text("iPhone").tag(false)
                            Text("iPad").tag(true)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 154)
                    }
                    .padding(.horizontal, inset).padding(.top, high < 595 ? 13 : 23)
                    Spacer(minLength: 0)
                    DeviceSurface(studio: studio, tab: $tab, tablet: tablet)
                        .frame(width: tablet ? min(640, frame.size.width - inset * 2) : min(316, frame.size.width - 28),
                               height: min(tablet ? 467 : 553, high - (high < 595 ? 112 : 145)))
                    Spacer(minLength: 0)
                    Label("Simulation on this Mac. Replies stay in the preview.", systemImage: "lock.fill")
                        .font(.system(size: 12.3, weight: .regular)).foregroundStyle(Color.sub)
                        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, inset)
                        .padding(.bottom, high < 595 ? 14 : 24)
                }
                .frame(width: frame.size.width,height: frame.size.height)
                .background(RadialGradient(colors: [Color.picked.opacity(0.80),Color.canvas],
                                           center: .center, startRadius: 7, endRadius: frame.size.width * 0.52))
            }
        }
    }
}

private struct DeviceSurface: View {
    @Bindable var studio: Studio
    @Binding var tab: DeviceTab
    let tablet: Bool
    private var current: Question { studio.question }

    var body: some View {
        GeometryReader { frame in
            let small = frame.size.height < 475
            let radius: CGFloat = tablet ? 24 : 39
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Text("9:41").font(.system(size: 11.5, weight: .bold))
                    Spacer()
                    if !tablet {
                        Capsule().fill(Color.rgb(0x0F1419)).frame(width: 75,height: 19).offset(x: 6)
                        Spacer()
                    }
                    Image(systemName: "cellularbars").font(.system(size: 10, weight: .bold))
                    Image(systemName: "wifi").font(.system(size: 10, weight: .bold))
                    Image(systemName: "battery.100").font(.system(size: 13, weight: .bold))
                }.padding(.horizontal, 22).frame(height: small ? 29 : 34).accessibilityHidden(true)
                HStack(spacing: 8) {
                    Mark(side: 23)
                    Text("AgentHub").font(.system(size: 15.5, weight: .bold)).tracking(-0.3)
                    Spacer()
                    Pill(title: "Sample",foreground: .sea,background: .picked)
                }.padding(.horizontal, 18).padding(.vertical, small ? 6 : 10)
                Hairline()
                ScrollView {
                    VStack(alignment: .leading, spacing: small ? 9 : 15) {
                        switch tab {
                        case .inbox: inbox(small: small)
                        case .servers:
                            pageTitle("Servers")
                            ForEach(studio.project.groupedServers) { item in
                                smallRow(item.name, "\(studio.project.definitions(item.key).filter(\.enabled).count) on")
                            }
                        case .profile:
                            pageTitle("Profiles")
                            smallRow(studio.lab.profile.label, "Active")
                            ForEach(studio.lab.visibleProjects) { project in
                                smallRow(project.name, project.id == studio.project.id ? "Open" : "Available")
                            }
                        case .activity:
                            pageTitle("Activity")
                            if studio.lab.activity.isEmpty {
                                Text("Changes you approve on the Mac appear here.").foregroundStyle(Color.sub)
                            }
                            ForEach(studio.lab.activity.prefix(12)) { item in
                                smallRow(item.title, item.date.formatted(date: .omitted, time: .shortened))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, tablet ? 25 : 19).padding(.vertical, small ? 11 : 19)
                }.id(tab.rawValue + current.id)
                Hairline()
                HStack(spacing: 0) {
                    ForEach(DeviceTab.allCases, id: \.self) { choice in
                        Button { tab = choice } label: {
                            VStack(spacing: 3) {
                                Image(systemName: choice.icon).font(.system(size: 15.5, weight: .medium))
                                Text(choice.rawValue).font(.system(size: 10.2, weight: .medium))
                            }.frame(maxWidth: .infinity, minHeight: 43)
                                .foregroundStyle(tab == choice ? Color.sea : Color.sub)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Preview " + choice.rawValue)
                        .accessibilityAddTraits(tab == choice ? .isSelected : [])
                    }
                }.padding(.horizontal, 8)
                Capsule().fill(Color.ink).frame(width: tablet ? 124 : 92, height: 4)
                    .padding(.bottom, 6).padding(.top, small ? 1 : 5).accessibilityHidden(true)
            }
            .background(Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius - 7, style: .continuous))
            .padding(8)
            .background(Color.rgb(0x182029), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.rgb(0x515962), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.16), radius: 15, y: 9)
        }
    }

    @ViewBuilder private func inbox(small: Bool) -> some View {
        HStack(spacing: 9) {
            Glyph(name: current.symbol,tone: current.tone, side: small ? 29 : 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(current.agent).font(.system(size: 13.5,weight: .semibold))
                Text(studio.project.name).font(.system(size: 12)).foregroundStyle(Color.sub)
            }
        }
        Text(current.prompt).font(.system(size: small ? 17.5 : 21, weight: .bold))
            .tracking(-0.3).fixedSize(horizontal: false, vertical: true)
        if let answer = current.answer {
            Label(answer, systemImage: "checkmark.circle.fill").font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.sea)
            Text("Reply recorded on this Mac.").font(.system(size: 12.5)).foregroundStyle(Color.sub)
            if let next = studio.project.questions.first(where: { $0.answer == nil }) {
                ActionButton(title: "Next question", icon: "arrow.right", primary: true) { studio.questionID = next.id }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(current.options, id: \.self) { option in
                    Button { studio.review(.answer(current.id, option)) } label: {
                        HStack {
                            Text(option).font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
                        }.foregroundStyle(Color.sea).padding(.horizontal, 14)
                            .frame(height: small ? 35 : 44)
                            .background(Color.pickedSoft, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.selectedLine))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Review answer, " + option)
                }
            }
            Text("Choose an answer to review on the Mac.").font(.system(size: 12.1))
                .foregroundStyle(Color.sub).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func pageTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 19, weight: .bold))
    }
    private func smallRow(_ text: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.system(size: 13.3, weight: .medium))
            Spacer()
            Text(detail).font(.system(size: 12)).foregroundStyle(Color.sub)
        }.padding(.vertical, 2)
    }
}
