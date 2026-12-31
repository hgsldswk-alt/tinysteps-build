import SwiftUI
import UserNotifications

extension StepsStore {
    func refreshReminderAuthorization() async {
        guard !isDemo else { return }
        reminderAuthorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}

enum ReminderClock {
    static let zone = TimeZone(secondsFromGMT: 0)!
    static func date(_ minute: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(minute) * 60)
    }
    static func minute(_ date: Date) -> Int {
        let clock = Day.calendar(zone)
        return clock.component(.hour, from: date) * 60 + clock.component(.minute, from: date)
    }
}

struct ReminderRow: View {
    let routineID: UUID?
    @EnvironmentObject private var store: StepsStore
    @State private var requesting = false
    @State private var attempted = false
    private var permission: Reminders.Permission {
        store.isDemo ? .enabled : Reminders.Permission(store.reminderAuthorization, attempted: attempted)
    }
    private var minute: Int? {
        if let id = routineID { return store.data.routines.first { $0.id == id }?.reminder }
        return store.data.reminder
    }
    private var time: Binding<Date> {
        Binding(get: {
            ReminderClock.date(self.minute ?? 540)
        }, set: { date in
            self.save(ReminderClock.minute(date))
        })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let label = Label(routineID == nil ? tr("每天轻提醒") : tr("每天提醒"), systemImage: "bell.fill")
            if minute != nil && permission != .enabled {
                HStack {
                    label
                    Spacer()
                    Button(tr("关闭提醒")) { setEnabled(false) }
                }
            } else {
                Toggle(isOn: Binding(get: { self.minute != nil }, set: { self.setEnabled($0) })) {
                    label
                }.disabled(permission == .denied)
            }
            if minute != nil {
                DatePicker(tr("提醒时间"), selection: time, displayedComponents: .hourAndMinute)
                    .environment(\.calendar, Day.calendar(ReminderClock.zone))
                    .environment(\.timeZone, ReminderClock.zone)
            }
            if permission == .denied {
                Text(tr("提醒开不了，其他功能照常")).font(.footnote).foregroundStyle(Palette.soft)
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    Link(tr("去系统设置"), destination: settings)
                }
            } else if permission == .retry {
                Text(tr("暂时无法申请通知权限，请重试。")).font(.footnote).foregroundStyle(Palette.soft)
                Button(tr("重试")) { setEnabled(true) }
            } else if permission == .pending && minute != nil {
                Text(tr("待授权")).font(.footnote).foregroundStyle(Palette.soft)
                Button(tr("启用提醒")) { setEnabled(true) }
            }
        }.disabled(requesting)
    }
    private func setEnabled(_ value: Bool) {
        guard value else { attempted = false; save(nil); return }
        if store.isDemo { save(540); return }
        requesting = true
        Task { @MainActor in
            let status = await Reminders.request()
            self.store.reminderAuthorization = status
            self.requesting = false
            self.attempted = true
            guard Reminders.allowed(status) else { return }
            if self.minute == nil { self.save(540) }
            else { self.store.sync() }
        }
    }
    private func save(_ value: Int?) {
        store.commit { data in
            if let id = routineID {
                guard let i = data.routines.firstIndex(where: { $0.id == id }) else { throw Problem.stale }
                data.routines[i].reminder = value
            } else { data.reminder = value }
        }
    }
}

enum Feedback {
    static func url(version: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "2522855586@qq.com"
        components.queryItems = [URLQueryItem(name: "subject", value: fmt("%@ %@ 意见反馈", tr("一小步"), version))]
        return components.url
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: StepsStore
    private var themes: [String] { [tr("杏子"), tr("蜂蜜"), tr("湖水"), tr("樱花")] }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0" }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageTitle(title: tr("设置")) { PebbleView().frame(width: 68, height: 56) }
                VStack(alignment: .leading, spacing: 16) {
                    Label(tr("主题色"), systemImage: "paintpalette.fill").font(.headline)
                    HStack {
                        ForEach(themes.indices, id: \.self) { i in
                            Button {
                                if i == 0 || store.pro { store.commit { $0.theme = i } }
                                else { store.showPlus() }
                            } label: {
                                VStack(spacing: 6) {
                                    Circle().fill(Palette.button(i)).frame(width: 39, height: 39)
                                        .overlay {
                                            if (store.pro ? store.data.theme : 0) == i {
                                                Image(systemName: "checkmark").foregroundStyle(Palette.soil)
                                            } else if i > 0 && !store.pro {
                                                Image(systemName: "lock.fill").font(.caption).foregroundStyle(Palette.soil)
                                            }
                                        }
                                    Text(themes[i]).font(.caption.bold())
                                }.frame(maxWidth: .infinity)
                            }
                        }
                    }
                    Divider()
                    Toggle(isOn: Binding(get: { store.data.haptics }, set: { enabled in
                        store.commit { $0.haptics = enabled }
                    })) { Label(tr("轻震动"), systemImage: "iphone.radiowaves.left.and.right") }
                }.paperCard()
                VStack(alignment: .leading, spacing: 13) {
                    ReminderRow(routineID: nil)
                    Text(tr("今天敲过一步，就不再发当天的轻提醒。")).font(.footnote).foregroundStyle(Palette.soft)
                    Divider()
                    link(tr("固定流程"), "repeat", .routines)
                }.paperCard()
                VStack(spacing: 8) {
                    link(tr("备份与导出"), "externaldrive.fill", .files)
                    Divider()
                    link(tr("小组件与实时活动"), "rectangle.on.rectangle", .widgetHelp)
                    Divider()
                    link(tr("已隐藏的模板"), "eye.slash", .hidden)
                }.paperCard()
                VStack(alignment: .leading, spacing: 12) {
                    if !store.pro { link(tr("高级版"), "leaf.fill", .premium) }
                    else { Label(tr("已解锁高级版"), systemImage: "checkmark.seal.fill") }
                    Button {
                        Task { await store.buy(restore: true) }
                    } label: {
                        Label(tr("恢复购买"), systemImage: "arrow.clockwise").frame(minHeight: 44)
                    }.disabled(store.buying || store.isDemo)
                    if store.buying { ProgressView() }
                    if let note = store.purchaseNote { Text(note).font(.footnote) }
                }.frame(maxWidth: .infinity, alignment: .leading).paperCard()
                VStack(alignment: .leading, spacing: 11) {
                    Text(tr("关于") + " · " + tr("一小步") + " " + version).font(.headline)
                    Text(tr("一步一步来。数据留在这台设备上，换机前记得导出备份。"))
                        .font(.callout).foregroundStyle(Palette.soft)
                    if let url = Feedback.url(version: version) {
                        Link(destination: url) { Label(tr("意见反馈"), systemImage: "envelope.fill") }
                        Text(verbatim: "2522855586@qq.com").font(.footnote).textSelection(.enabled)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).paperCard()
            }.pageWidth()
        }
    }
    private func link(_ title: String, _ icon: String, _ route: Route) -> some View {
        Button { store.path.append(route) } label: {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.bold())
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
    }
}

struct WidgetGuide: View {
    @EnvironmentObject private var store: StepsStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    ArtImage("StoneWorried").frame(width: 75, height: 80)
                        .shadow(color: Palette.soil.opacity(0.23), radius: 4, x: 3, y: 4)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(tr("现在这一步")).font(.caption.bold())
                        Text(store.data.current?.steps.first?.title ?? tr("把笔放进笔筒")).font(.headline)
                        Label(tr("敲掉它"), systemImage: "checkmark").font(.footnote.bold())
                            .foregroundStyle(.white).padding(.horizontal, 18).frame(minHeight: 38)
                            .background { StitchedSurface(theme: 0) }
                    }
                    Spacer()
                }.paperCard()
                Label(tr("主屏幕"), systemImage: "square.grid.2x2").font(.headline)
                Text(tr("长按主屏幕空白处，添加“一小步”。小号可直接敲掉一步，中号还能看后两步或石庭。"))
                Label(tr("锁定屏幕"), systemImage: "lock.fill").font(.headline)
                Text(tr("自定义锁屏，点时钟下方添加长条步骤或圆形今日步数。"))
                Label(tr("实时活动"), systemImage: "bolt.horizontal.circle").font(.headline)
                Text(tr("开始一件事后，可在锁屏或灵动岛完成、跳过。若未显示，请在系统设置中允许实时活动。"))
                if !store.pro {
                    Button { store.showPlus() } label: {
                        Label(tr("中号步骤组件和石庭组件"), systemImage: "lock.fill").compactAction()
                    }
                }
            }.pageWidth()
        }.navigationTitle(tr("小组件与实时活动"))
    }
}
