import SwiftUI
import StoreKit
import WidgetKit
import UserNotifications

enum SectionTab: Int, CaseIterable {
    case now, library, garden, review, settings
    var title: String {
        switch self {
        case .now: return tr("现在")
        case .library: return tr("模板")
        case .garden: return tr("石庭")
        case .review: return tr("回顾")
        case .settings: return tr("设置")
        }
    }
    var icon: String {
        switch self {
        case .now: return "leaf.fill"
        case .library: return "doc.text"
        case .garden: return "TabGarden"
        case .review: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}

enum EditModeKind: Hashable {
    case preview, imported, active(UUID, UUID), routine(UUID)
}
enum Route: Hashable {
    case library(Category?), compose, editor(Plan, EditModeKind)
    case split(StepSplit)
    case focus(UUID, UUID, Int), done(UUID), card(Plan), premium, files, routines, hidden
    case poster(UUID), report(Date), garden(Date), widgetHelp

    var holdsDraft: Bool {
        switch self {
        case .compose, .editor, .split: return true
        default: return false
        }
    }
}

struct IncomingLink {
    let url: URL
    let notification: Bool
    var request: UNNotificationRequest? = nil

    func needsConfirmation(in path: [Route]) -> Bool {
        guard url.scheme == "tinysteps", let host = url.host,
              ["now", "garden", "library", "routine", "template"].contains(host) else { return false }
        return path.contains(where: \.holdsDraft)
    }
}

@MainActor
final class StepsStore: ObservableObject {
    let demo: String?
    @Published var data = StepsData() {
        didSet {
            guard !splits.isEmpty else { return }
            splits = splits.filter { id, receipt in
                data.runs.contains { $0.id == id && receipt.matches($0) }
            }
        }
    }
    @Published var tab = SectionTab.now
    @Published var path: [Route] = []
    @Published var pendingLink: IncomingLink?
    @Published var month = Day.first(Date())
    @Published var alert: String?
    @Published var unreadable = false
    @Published var now = Date()
    @Published var pro = false
    @Published var product: Product?
    @Published var buying = false
    @Published var purchaseNote: String?
    @Published private(set) var flight: KnockFlight?
    private var splits: [UUID: StepSplit.Receipt] = [:]
    var lastSplit: StepSplit.Receipt? {
        guard let run = data.current, let receipt = splits[run.id], receipt.matches(run) else { return nil }
        return receipt
    }
    var busy: Bool { flight != nil }
    @Published var reminderAuthorization: UNAuthorizationStatus = .notDetermined
    @Published var reviewCandidate = false
    var receiptEpoch = 0
    var focusNoticeTask: Task<Void, Never>?
    private var timeZone = TimeZone.current
    var isDemo: Bool { demo != nil }
    var accent: Color { Palette.tint(pro ? data.theme : 0) }

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        demo = arguments.firstIndex(of: "-demo").flatMap { arguments.dropFirst($0 + 1).first }
        if let demo { configureDemo(demo) }
        else { pro = Access.pro; reload() }
    }

    func reload() {
        guard !isDemo else { return }
        do {
            let updated = try Vault.shared.read()
            if updated.version != data.version { data = updated }
            unreadable = false
            now = Date()
            if case let .focus(id, revision, _) = path.last,
               !data.active.contains(where: { $0.id == id && $0.revision == revision }) {
                path = data.runs.contains { $0.id == id && $0.finished } ? [.done(id)] : []
            }
        } catch { unreadable = true }
    }

    func activate() {
        guard !isDemo else { return }
        let oldMonth = String(Day.key(now, zone: timeZone).prefix(7))
        let selected = String(Day.key(month, zone: timeZone).prefix(7))
        reload()
        if selected == oldMonth {
            month = Day.first(now)
        } else if timeZone != TimeZone.current, let anchor = Day.parse(selected + "-15") {
            month = Day.first(anchor)
        }
        timeZone = .current
        guard !unreadable else { return }
        Task {
            await self.refreshReminderAuthorization()
            await self.refreshPurchase()
        }
        sync()
    }

    func sync(start: Bool = false, restored: Bool = false) {
        guard !isDemo, !unreadable else { return }
        let value = data
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            await Live.sync(value, start: start, restored: restored)
            await Reminders.sync(value)
        }
    }

    func report(_ error: Error) {
        if let problem = error as? Problem {
            switch problem {
            case .premium: showPlus()
            case .corrupt: unreadable = true
            case .stale: reload(); alert = problem.localizedDescription
            default: alert = problem.localizedDescription
            }
        } else { alert = error.localizedDescription }
    }

    @discardableResult
    func commit(start: Bool = false, _ action: (inout StepsData) throws -> Void) -> Bool {
        do {
            if isDemo {
                var copy = data
                try action(&copy)
                try copy.validate()
                data = copy
            } else {
                data = try Vault.shared.update(action)
                sync(start: start)
            }
            return true
        } catch {
            report(error)
            return false
        }
    }

    func home(_ destination: SectionTab = .now) {
        tab = destination
        path = []
    }
    func showPlus() {
        if !isDemo || demo == "paywall" {
            if path.last != .premium { path.append(.premium) }
        }
    }
    func choose(_ id: UUID) {
        guard id != data.current?.id else { return }
        commit {
            guard $0.active.contains(where: { $0.id == id }) else { throw Problem.stale }
            $0.focusedID = id
        }
    }
    func start(_ plan: Plan, routine: UUID? = nil) {
        let paid = pro
        if commit(start: true, { _ = try $0.start(plan, routineID: routine, at: self.isDemo ? self.now : Date(), premium: paid) }) {
            home()
        }
    }
    func saveRoutine(_ plan: Plan, mode: EditModeKind = .preview) {
        if commit({ data in
            let full = try mode.fullPlan(plan, in: data)
            try data.saveRoutine(full, premium: self.pro)
        }) { alert = tr("已存入固定流程") }
    }
    func saveTemplate(_ plan: Plan, mode: EditModeKind = .preview) {
        if commit({ data in
            let full = try mode.fullPlan(plan, in: data)
            try data.saveTemplate(mode == .preview || mode == .imported ? full : full.copy(), premium: self.pro)
        }) { alert = tr("已存入模板库") }
    }
    func skip(_ run: Journey) {
        guard !busy else { return }
        if commit({ try $0.advance(id: run.id, revision: run.revision, skip: true) }) { home() }
    }

    func beginSplit(_ run: Journey) {
        guard !busy, path.isEmpty, let target = StepSplit(run), run == data.current else { return }
        guard target.capacity >= 2 else {
            alert = tr("已到 60 步上限，包含做完的步骤。可以直接修改这一步的文字。")
            return
        }
        path.append(.split(target))
    }

    func applySplit(_ target: StepSplit, text: String) {
        guard !busy, path.last == .split(target) else { return }
        var receipt: StepSplit.Receipt?
        guard commit({ receipt = try $0.split(target, text: text) }) else { return }
        splits[target.journeyID] = receipt
        home()
    }

    func undoSplit(_ receipt: StepSplit.Receipt) {
        guard !busy, path.isEmpty, lastSplit?.revision == receipt.revision else { return }
        commit { try $0.undoSplit(receipt) }
    }

    func knock(_ run: Journey, reduce: Bool) {
        guard !busy else { return }
        let feedback = data.haptics && !isDemo ? UIImpactFeedbackGenerator(style: .rigid) : nil
        feedback?.prepare()
        let date = isDemo ? now : Date()
        guard commit({ try $0.advance(id: run.id, revision: run.revision, skip: false, at: date) }) else { return }
        now = date
        let knock = KnockFlight(source: run, start: Date())
        if !reduce { flight = knock }
        home()
        feedback?.impactOccurred(intensity: knock.isFinal ? 1 : 0.82)
        if reduce {
            finishKnock(knock)
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(knock.presentationDuration + 0.1))
            self.land(knock)
        }
    }

    func land(_ knock: KnockFlight) {
        guard flight?.source.id == knock.source.id, flight?.source.revision == knock.source.revision else { return }
        flight = nil
        finishKnock(knock)
    }

    private func finishKnock(_ knock: KnockFlight) {
        if knock.isFinal && path.isEmpty && tab == .now {
            path = [.done(knock.source.id)]
        }
        if !isDemo { reviewCandidate = true }
    }

    func undo(_ run: Journey) {
        guard !busy else { return }
        if commit(start: run.finished, { try $0.undo(run) }) { home() }
    }

    func open(_ url: URL, notification: Bool = false, discardingDraft: Bool = false,
              request: UNNotificationRequest? = nil) {
        guard !isDemo else { return }
        reload()
        guard !unreadable else { return }
        if let request, !Reminders.isCurrent(request, in: data) { return }
        let link = IncomingLink(url: url, notification: notification, request: request)
        if !discardingDraft && link.needsConfirmation(in: path) {
            if pendingLink == nil { pendingLink = link }
            return
        }
        if url.isFileURL { importTemplate(url); return }
        guard url.scheme == "tinysteps" else { return }
        let id = UUID(uuidString: url.lastPathComponent)
        switch url.host {
        case "now":
            home()
            if let id, let run = data.runs.first(where: { $0.id == id }) {
                if run.finished { path = [.done(id)] }
                else if !run.retired { choose(id) }
            }
        case "library": home(.library)
        case "template":
            if let plan = Catalog.all.first(where: { $0.id == url.lastPathComponent }) {
                path = [.editor(plan, .preview)]
            }
        case "garden": month = Day.first(now); home(.garden)
        case "plus": if !pro { showPlus() }
        case "routine":
            guard let id, data.routines.contains(where: { $0.id == id }) else { return }
            if let run = data.active.first(where: { $0.routineID == id }) { choose(run.id); home() }
            else if notification, let request {
                if commit(start: true, { state in
                    guard Reminders.isCurrent(request, in: state),
                          let routine = state.routines.first(where: { $0.id == id }) else { throw Problem.stale }
                    if let active = state.active.first(where: { $0.routineID == id }) { state.focusedID = active.id }
                    else { _ = try state.start(routine.plan, routineID: id, premium: self.pro) }
                }) { home() }
            }
            else { path = [.routines] }
        default: break
        }
    }

    func importTemplate(_ url: URL) {
        do {
            let plan = try Transfer.importPlan(Transfer.read(url, limit: Transfer.planLimit))
            path.append(.editor(plan, .imported))
        } catch { report(error) }
    }
}

extension StepsStore {
    private func configureDemo(_ screen: String) {
        let cal = Day.calendar()
        let date = cal.date(from: DateComponents(year: 2026, month: 5, day: 22, hour: 11, minute: 20)) ?? Date()
        now = date
        month = Day.first(date)
        pro = screen != "paywall"
        guard screen != "empty", let desk = Catalog.all.first(where: { $0.id == "desk" }) else { return }
        var sample = StepsData()
        func play(_ plan: Plan, _ day: Int, _ count: Int) {
            let end = cal.date(byAdding: .day, value: day - 1, to: month) ?? month
            let start = end.addingTimeInterval(10 * 3600)
            guard let id = try? sample.start(plan, at: start, premium: true) else { return }
            for i in 0..<min(count, plan.steps.count) {
                guard let run = sample.current, run.id == id else { break }
                try? sample.advance(id: id, revision: run.revision, skip: false,
                                    at: start.addingTimeInterval(Double(i + 1) * 80))
            }
        }
        for (index, key) in ["wake", "dishes", "pack", "report", "desk", "shower", "review", "walk"].enumerated() {
            let day = [2, 4, 7, 8, 9, 10, 15, 20][index]
            if let plan = Catalog.all.first(where: { $0.id == key }) { play(plan, day, 60) }
        }
        if let wake = Catalog.all.first(where: { $0.id == "wake" }) { try? sample.saveRoutine(wake, premium: true) }
        if let second = Catalog.all.first(where: { $0.id == "email" }) { play(second, 21, 1) }
        play(desk, 22, screen == "done" ? 60 : 2)
        sample.gardens[Day.month(date)] = [
            Placement(id: "pine", x: 0.15, y: 0.17), Placement(id: "lantern", x: 0.84, y: 0.22),
            Placement(id: "koi", x: 0.78, y: 0.81), Placement(id: "cat", x: 0.19, y: 0.79),
            Placement(id: "daisy", x: 0.34, y: 0.16), Placement(id: "moss", x: 0.50, y: 0.88)
        ]
        data = sample
        switch screen {
        case "templates": tab = .library
        case "steps": path = [.editor(desk, .preview)]
        case "focus":
            if let run = sample.current { path = [.focus(run.id, run.revision, 120)] }
        case "done":
            if let run = sample.runs.first { path = [.done(run.id)] }
        case "garden": tab = .garden
        case "stats": tab = .review
        case "card": path = [.card(desk)]
        case "paywall": path = [.premium]
        default: break
        }
    }
}
