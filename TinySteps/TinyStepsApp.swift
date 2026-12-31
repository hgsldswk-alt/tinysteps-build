import SwiftUI
import StoreKit
import BackgroundTasks
import Combine
import UserNotifications

var unitTestHost: Bool {
    #if DEBUG
    let process = ProcessInfo.processInfo
    if process.environment["TINYSTEPS_UNIT_HOST"] == "1" { return true }
    return process.environment["XCTestConfigurationFilePath"] != nil && !process.arguments.contains("-demo")
    #else
    return false
    #endif
}

final class NoticeRouter: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published var route: IncomingLink?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if !unitTestHost && !ProcessInfo.processInfo.arguments.contains("-demo") {
            UNUserNotificationCenter.current().delegate = self
        }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        Reminders.noteDelivery(request.identifier)
        if let link = request.content.userInfo["route"] as? String, let url = URL(string: link) {
            await MainActor.run { self.route = IncomingLink(url: url, notification: true, request: request) }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.identifier.hasPrefix(FocusNotice.prefix) { return [] }
        guard Reminders.mayPresent(notification.request) else { return [] }
        Reminders.noteDelivery(notification.request.identifier)
        return [.banner, .sound]
    }
}

enum Maintenance {
    static let identifier = "com.hgsldswk.tinysteps.daily"
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Day.calendar().dateInterval(of: .day, for: Date())?.end
        try? BGTaskScheduler.shared.submit(request)
    }

    static func run() async {
        schedule()
        try? Vault.shared.snapshot()
        guard let data = try? Vault.shared.read() else { return }
        await Reminders.sync(data)
        await Live.sync(data)
    }
}

@main
@MainActor
struct TinyStepsApp: App {
    @UIApplicationDelegateAdaptor(NoticeRouter.self) private var router
    @StateObject private var store = unitTestHost ? StepsStore(arguments: ["-demo", "empty"]) : StepsStore()
    @State private var artReady = false
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            if unitTestHost { Color.clear } else { application }
        }
        .backgroundTask(.appRefresh(Maintenance.identifier)) {
            if !unitTestHost && !ProcessInfo.processInfo.arguments.contains("-demo") { await Maintenance.run() }
        }
    }

    private var application: some View {
            ZStack {
                if artReady {
                    RootView()
                } else {
                    Palette.paper.ignoresSafeArea()
                }
            }
                .task {
                    guard !artReady else { return }
                    await ArtCache.preload()
                    artReady = true
                }
                .environmentObject(store)
                .environment(\.calendar, Day.calendar())
                .tint(store.accent)
                .task { await store.listen() }
                .onChange(of: phase, initial: true) { _, p in
                    guard !store.isDemo else { return }
                    if p == .active { store.activate() }
                    if p == .background {
                        Maintenance.schedule()
                        try? Vault.shared.snapshot()
                    }
                }
                .onReceive(router.$route.compactMap { $0 }) { link in
                    store.open(link.url, notification: true, request: link.request)
                    DispatchQueue.main.async { self.router.route = nil }
                }
                .onOpenURL { store.open($0) }
                .onReceive(NotificationCenter.default.publisher(for: .tinyStepsChanged)) { _ in store.reload() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in store.activate() }
                .onReceive(Timer.publish(every: 45, on: .main, in: .common).autoconnect()) { _ in
                    if phase == .active && !store.busy { store.reload() }
                }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: StepsStore
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var phase
    @AppStorage("reviewed") private var reviewed = ""
    var body: some View {
        Group {
            if store.unreadable {
                NavigationStack { FilesView(recovering: true).background { DeskSurface() } }
            } else {
                NavigationStack(path: $store.path) {
                    Group {
                        switch store.tab {
                        case .now: HomeView()
                        case .library: LibraryView(category: nil)
                        case .garden: GardenView()
                        case .review: ReviewView()
                        case .settings: SettingsView()
                        }
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) { dock }
                    .background { DeskSurface() }
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Route.self) { route in
                        destination(route)
                            .toolbar(route == .premium ? .hidden : .visible, for: .navigationBar)
                            .navigationBarTitleDisplayMode(.inline)
                            .background { DeskSurface() }
                            .toolbarBackground(Palette.paper, for: .navigationBar)
                    }
                }
            }
        }
        .alert(tr("一小步"), isPresented: Binding(get: { store.alert != nil }, set: { if !$0 { store.alert = nil } })) {
            Button(tr("好")) { store.alert = nil }
        } message: { Text(store.alert ?? "") }
        .alert(tr("离开编辑页？"), isPresented: Binding(get: { store.pendingLink != nil },
                    set: { if !$0 { store.pendingLink = nil } }), presenting: store.pendingLink) { link in
            Button(tr("继续编辑"), role: .cancel) {}
            Button(tr("放弃并打开"), role: .destructive) {
                store.open(link.url, notification: link.notification, discardingDraft: true, request: link.request)
            }
        } message: { _ in Text(tr("离开后，未保存的修改会丢失。")) }
        .onChange(of: store.reviewCandidate) { _, ready in
            guard ready, !store.isDemo else { return }
            store.reviewCandidate = false
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1"
            guard reviewed != version,
                  Set(store.data.runs.flatMap { $0.done.map(\.day) }).count >= 2 else { return }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                guard self.phase == .active, self.store.path.isEmpty, self.store.tab == .now,
                      !self.store.busy, !self.store.unreadable, self.store.alert == nil, self.reviewed != version else { return }
                self.reviewed = version
                self.requestReview()
            }
        }
    }

    private var dock: some View {
        HStack(spacing: 1) {
            ForEach(SectionTab.allCases, id: \.rawValue) { item in
                let selected = store.tab == item
                Button {
                    if !store.busy { store.tab = item }
                } label: {
                    VStack(spacing: 3) {
                        Group {
                            if item == .garden {
                                ArtCache.image(item.icon).renderingMode(.template)
                                    .resizable().scaledToFit().frame(width: 28, height: 21)
                            } else {
                                Image(systemName: item.icon).font(.system(size: 21, weight: .medium))
                            }
                        }
                        .frame(height: 23).accessibilityHidden(true)
                        Text(item.title).font(.caption.weight(selected ? .bold : .medium))
                            .minimumScaleFactor(0.72).lineLimit(1)
                    }
                    .foregroundStyle(selected ? store.accent : Palette.soft)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(Palette.edge.opacity(0.56).shadow(.inner(color: .black.opacity(0.15), radius: 2, y: 2)))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("tab." + String(item.rawValue))
            }
        }
        .buttonStyle(.plain)
        .padding(4)
        .background { PaperSurface(radius: 18) }
        .shadow(color: Palette.soil.opacity(0.15), radius: 6, y: 3)
        .frame(maxWidth: 620).padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .library(let category): LibraryView(category: category)
        case .compose: ComposeView()
        case .editor(let plan, let mode): EditorView(plan: plan, mode: mode)
        case .split(let target): SplitStepView(target: target)
        case .focus(let id, let revision, let seconds): FocusView(id: id, revision: revision, seconds: seconds)
        case .done(let id): DoneView(id: id)
        case .card(let plan): PosterView(content: .steps(plan))
        case .poster(let id):
            if let run = store.data.runs.first(where: { $0.id == id }) { PosterView(content: .done(run)) }
        case .report(let date): PosterView(content: .report(MonthReport(store.data, date)))
        case .garden(let date): PosterView(content: .garden(MonthReport(store.data, date)))
        case .premium: PaywallView()
        case .files: FilesView(recovering: false)
        case .routines: RoutinesView()
        case .hidden: HiddenView()
        case .widgetHelp: WidgetGuide()
        }
    }
}
