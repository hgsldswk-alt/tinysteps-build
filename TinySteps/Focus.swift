import SwiftUI
import Combine
import UserNotifications

struct FocusCountdown {
    typealias Instant = ContinuousClock.Instant
    private(set) var deadline: Instant?
    private(set) var remaining: Duration
    private let total: Duration

    init(seconds: Int, at now: Instant = ContinuousClock().now) {
        total = .seconds(max(0, seconds))
        remaining = total
        deadline = now.advanced(by: total)
    }

    var paused: Bool { deadline == nil && remaining > .zero }
    var displaySeconds: Int { Int(ceil(remaining / .seconds(1))) }
    var progress: CGFloat { total > .zero ? CGFloat(min(1, max(0, remaining / total))) : 0 }

    @discardableResult
    mutating func update(at now: Instant = ContinuousClock().now) -> Bool {
        guard let deadline else { return false }
        remaining = min(remaining, max(.zero, now.duration(to: deadline)))
        guard remaining == .zero else { return false }
        self.deadline = nil
        return true
    }
    mutating func pause(at now: Instant = ContinuousClock().now) {
        update(at: now)
        deadline = nil
    }
    mutating func resume(at now: Instant = ContinuousClock().now) {
        if paused { deadline = now.advanced(by: remaining) }
    }
}

extension FocusNotice {
    static func shouldSignal(id: UUID, revision: UUID, in vault: Vault) -> Bool {
        guard let latest = try? vault.read() else { return false }
        return isCurrent(identifier(id, revision), in: latest)
    }

    static func replace(id: UUID, revision: UUID, deadline: ContinuousClock.Instant?) async {
        await Reminders.lane.run {
            let center = UNUserNotificationCenter.current()
            let key = identifier(id, revision)
            center.removePendingNotificationRequests(withIdentifiers: [key])
            center.removeDeliveredNotifications(withIdentifiers: [key])
            guard let data = try? Vault.shared.read() else { return }
            guard let deadline, isCurrent(key, in: data),
                  Reminders.allowed(await center.notificationSettings().authorizationStatus) else {
                await Reminders.reconcile(data)
                return
            }

            await Reminders.reconcile(data, reserving: 1)
            let latest = try? Vault.shared.read()
            let interval = ContinuousClock().now.duration(to: deadline) / .seconds(1)
            if interval > 0, let latest, isCurrent(key, in: latest) {
                let content = UNMutableNotificationContent()
                content.title = tr("专注计时")
                content.body = tr("时间到了，按自己的节奏来。")
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                let request = UNNotificationRequest(identifier: key, content: content, trigger: trigger)
                do { try await center.add(request); return }
                catch { /* Return the unused slot below. */ }
            }
            await Reminders.reconcile(data)
        }
    }
}

struct FocusView: View {
    let id: UUID
    let revision: UUID
    let seconds: Int
    @EnvironmentObject private var store: StepsStore
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @State private var timer: FocusCountdown
    @State private var ticking = false
    private var remaining: Int { timer.displaySeconds }

    init(id: UUID, revision: UUID, seconds: Int) {
        self.id = id
        self.revision = revision
        self.seconds = seconds
        _timer = State(initialValue: FocusCountdown(seconds: seconds))
    }

    var body: some View {
        ScrollView {
            if let run = store.data.active.first(where: { $0.id == id && $0.revision == revision }),
               let step = run.steps.first {
                VStack(spacing: 22) {
                    VStack(spacing: 8) {
                        Text(tr("现在这一步")).font(.headline).foregroundStyle(Palette.umber)
                        Text(step.title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                            .foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    dial
                    controls(run)
                }.pageWidth(460)
            } else {
                VStack(spacing: 16) {
                    ArtImage("StoneCalm").frame(width: 102, height: 92)
                    Text(tr("这一步已经变了，请查看最新进度。"))
                        .font(.headline).multilineTextAlignment(.center).foregroundStyle(Palette.ink)
                }.frame(maxWidth: .infinity).paperCard().pageWidth(460)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { updateNotice(timer.deadline) }
        .onDisappear { updateNotice(nil) }
        .onChange(of: phase, initial: true) { _, next in
            guard !store.isDemo else { return }
            if next == .active && timer.update() { updateNotice(nil) }
            ticking = next == .active
        }
        .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { _ in
            guard ticking, phase == .active, timer.deadline != nil else { return }
            if timer.update() {
                updateNotice(nil)
                if store.data.haptics, FocusNotice.shouldSignal(id: id, revision: revision, in: .shared) {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                }
            }
        }
    }

    private var dial: some View {
        let face = remaining == 0 ? "StoneHappy" : (timer.paused ? "StoneSleep" : "StoneCalm")
        return Circle()
            .fill(Palette.panel)
            .overlay {
                ArtCache.image("PaperWeave").resizable(resizingMode: .tile)
                    .opacity(scheme == .dark ? 0.035 : 0.74).clipShape(Circle())
                    .accessibilityHidden(true)
            }
            .shadow(color: Palette.soil.opacity(0.2), radius: 11, y: 7)
            .overlay {
                Circle().stroke(store.accent.opacity(0.14), lineWidth: 11)
                Circle().trim(from: 0, to: timer.progress)
                    .stroke(store.accent, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .overlay {
                GeometryReader { geo in
                    let side = geo.size.width
                    VStack(spacing: side * 0.03) {
                        ArtImage(face).frame(width: side * 0.34, height: side * 0.30)
                            .shadow(color: Palette.soil.opacity(0.24), radius: 4, y: 4)
                        Text(String(format: "%02d:%02d", remaining / 60, remaining % 60))
                            .font(.system(size: side * 0.21, weight: .bold, design: .rounded))
                            .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                            .foregroundStyle(Palette.ink).accessibilityIdentifier("focus.timer")
                    }
                    .frame(width: side * 0.8)
                    .position(x: side / 2, y: side / 2)
                }
            }
            .aspectRatio(1, contentMode: .fit).frame(maxWidth: 316).padding(12)
    }

    private func controls(_ run: Journey) -> some View {
        VStack(spacing: 12) {
            if remaining == 0 {
                Text(tr("时间到了，按自己的节奏来。"))
                    .foregroundStyle(Palette.soft).multilineTextAlignment(.center)
            }
            Button { store.knock(run, reduce: reduce) } label: { Text(tr("敲掉它")) }
                .buttonStyle(MainAction()).accessibilityIdentifier("focus.done")
            HStack(spacing: 12) {
                Button { store.skip(run) } label: { Text(tr("跳过")) }
                    .disabled(run.steps.count <= 1)
                Button {
                    if remaining == 0 { reset(); return }
                    if timer.paused { timer.resume() } else { timer.pause() }
                    updateNotice(timer.deadline)
                } label: {
                    if remaining == 0 {
                        Text(tr("再来一轮"))
                    } else {
                        Label(timer.paused ? tr("继续") : tr("暂停"),
                              systemImage: timer.paused ? "play.fill" : "pause.fill")
                    }
                }
            }
            .buttonStyle(PaperAction())
        }
        .padding(20)
        .background { PaperSurface(radius: 30, stacked: true) }
        .padding(.bottom, 10)
    }

    private func reset() {
        timer = FocusCountdown(seconds: seconds)
        updateNotice(timer.deadline)
    }

    private func updateNotice(_ end: ContinuousClock.Instant?) {
        guard !store.isDemo else { return }
        let previous = store.focusNoticeTask
        store.focusNoticeTask = Task { [id, revision] in
            await previous?.value
            await FocusNotice.replace(id: id, revision: revision, deadline: end)
        }
    }
}

struct DoneView: View {
    let id: UUID
    @EnvironmentObject private var store: StepsStore
    var body: some View {
        ScrollView {
            if let run = store.data.runs.first(where: { $0.id == id && $0.finished }) {
                VStack(spacing: 16) {
                    Text(tr("这块石头搬走了")).font(.largeTitle.bold())
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    CairnView(count: run.done.count, animate: !store.isDemo)
                        .frame(maxWidth: 410)
                    VStack(spacing: 12) {
                        Text(run.title).font(.title.bold()).multilineTextAlignment(.center)
                        Text(fmt("敲掉 %d 步 · 用了 %d 分钟", run.total, run.elapsed))
                            .font(.headline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                        Button {
                            if let key = run.done.last?.day, let d = Day.parse(String(key.prefix(7)) + "-15") {
                                store.month = Day.first(d)
                            }
                            store.home(.garden)
                        } label: { Text(tr("放进石庭")) }
                            .buttonStyle(MainAction()).accessibilityIdentifier("done.garden")
                        Button { store.path.append(.poster(run.id)) } label: {
                            Label(tr("分享完成卡"), systemImage: "square.and.arrow.up")
                        }.buttonStyle(PaperAction())
                    }
                    .frame(maxWidth: .infinity).padding(20)
                    .background { PaperSurface(radius: 30, stacked: true) }
                    .padding(.bottom, 10)
                    HStack(spacing: 16) {
                        Button { store.saveRoutine(run.plan) } label: {
                            Label(tr("存为固定流程"), systemImage: "repeat").frame(minHeight: 44)
                        }
                        if store.data.lastCompletion == run.id {
                            Spacer(minLength: 0)
                            Button { store.undo(run) } label: {
                                Label(tr("撤销"), systemImage: "arrow.uturn.backward").frame(minHeight: 44)
                            }.accessibilityIdentifier("done.undo")
                        }
                    }.font(.subheadline.bold())
                    Button { store.path.append(.card(run.plan)) } label: {
                        Label(tr("分享步骤卡"), systemImage: "list.number").compactAction()
                    }
                }.foregroundStyle(Palette.ink).pageWidth(500)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
