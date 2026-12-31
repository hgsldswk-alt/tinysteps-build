import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: StepsStore
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var heading: CGFloat = 39
    @ScaledMetric(relativeTo: .title2) private var stepSize: CGFloat = 24
    @State private var previousPage = false
    @State private var turn: HomeTurn?
    private var today: Int { store.data.steps(on: Day.key(store.now)) }
    private var flight: KnockFlight? { reduce ? nil : store.flight }
    private var current: Journey? { flight?.source ?? store.data.current }

    var body: some View {
        GeometryReader { geo in
            let height = max(0, geo.size.height - geo.safeAreaInsets.bottom - geo.safeAreaInsets.top)
            let width = min(geo.size.width, min(550, max(400, height * 0.63)))
            ScrollView {
                VStack(spacing: 0) {
                    todayBar
                    if let run = current {
                        pages(run, width: width, height: height)
                            .contentShape(Rectangle())
                            .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { gesture in
                                let shift = gesture.translation
                                guard abs(shift.width) > abs(shift.height) * 1.4 else { return }
                                switchRun(shift.width < 0 ? 1 : -1, run: run)
                            })
                            .marker("home.step")
                    } else {
                        WelcomeView(today: today).pageWidth(510).marker("home.empty")
                    }
                }
                .disabled(store.busy || turn != nil)
                .frame(width: width)
                .frame(maxWidth: .infinity, minHeight: height, alignment: .center)
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        }
        .onChange(of: current) { old, new in
            defer { previousPage = false }
            guard !reduce, !store.busy, store.path.isEmpty, let old, let new else {
                turn = nil
                return
            }
            turn = HomeTurn(from: old, to: new, previousPage: previousPage, start: Date())
        }
        .onChange(of: reduce) { _, enabled in
            guard enabled else { return }
            turn = nil
            if let flight = store.flight { store.land(flight) }
        }
        .task(id: turn?.start) {
            guard let turn else { return }
            try? await Task.sleep(for: .seconds(turn.duration))
            if !Task.isCancelled { self.turn = nil }
        }
    }

    private var todayBar: some View {
        HStack(spacing: 2) {
            Button { store.path.append(.routines) } label: {
                arrow("repeat", tr("固定流程"))
            }
            Button {
                store.month = Day.first(store.now)
                store.home(.garden)
            } label: {
                Text(current != nil ? fmt("今天敲了 %d 步", today) : tr("我的石庭")).font(.headline)
                    .multilineTextAlignment(.center).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityHint(tr("我的石庭"))
            Button { store.path.append(.library(nil)) } label: {
                arrow("plus", tr("开新的事"))
            }.accessibilityIdentifier("new")
        }
        .font(.body.weight(.semibold)).foregroundStyle(Palette.umber)
        .padding(.horizontal, 14).buttonStyle(.plain)
    }

    private func switchRun(_ direction: Int, run: Journey) {
        let runs = store.data.active
        guard runs.count > 1, let i = runs.firstIndex(where: { $0.id == run.id }) else { return }
        choose(runs[(i + direction + runs.count) % runs.count], backward: direction < 0)
    }

    private func choose(_ run: Journey, backward: Bool) {
        guard !store.busy, turn == nil, run.id != current?.id else { return }
        previousPage = backward
        store.choose(run.id)
    }

    private func pages(_ run: Journey, width: CGFloat, height: CGFloat) -> some View {
        let change = reduce || store.busy ? nil : turn
        let knock = flight
        return TimelineView(.animation(paused: change == nil && knock == nil)) { frame in
            let hit = knock?.phase(at: frame.date) ?? 1
            let phase = change?.phase(at: frame.date) ?? 1
            layers(run, width: width, turn: change?.kind == .page ? change : nil, phase: phase) { page, step in
                active(page, step, width: width, height: height, hit: hit,
                       cardTurn: change?.kind == .card ? change : nil, phase: phase)
                    .id(page.id)
            }
            .clipped()
            .onChange(of: knock?.canFinish(at: frame.date) == true, initial: true) { _, ready in
                if ready, let knock { store.land(knock) }
            }
        }
    }

    private func layers<Content: View>(_ run: Journey, width: CGFloat, turn: HomeTurn?, phase: CGFloat,
                                       @ViewBuilder content: (Journey, Step) -> Content) -> some View {
        TurningStack(phase: phase) {
            if let step = run.steps.first {
                content(run, step)
                    .placed(turn?.pose(incoming: true, phase: phase) ?? HomePose(), width: width)
            }
            if let turn, let step = turn.source.steps.first {
                content(turn.source, step)
                    .placed(turn.pose(incoming: false, phase: phase), width: width)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    private func active(_ run: Journey, _ step: Step, width: CGFloat, height: CGFloat,
                        hit: CGFloat, cardTurn: HomeTurn?, phase: CGFloat) -> some View {
        let compact = height < 620
        let gap = min(25, max(4, (height - width * 0.5625 - 423) / 4))
        let trayWidth = min(width, max(266, (height - (compact ? 395 : 422)) * 16 / 9))
        let count = flight?.done ?? run.done.count
        return VStack(spacing: 0) {
            taskTitle(run, step, compact: compact)
            BoulderView(progress: Double(count) / Double(max(1, run.total)),
                        impactPhase: hit, stepCount: run.total)
                .frame(width: trayWidth, height: trayWidth * 9 / 16)
                .anchorPreference(key: FlightPoints.self, value: .bounds) { [.tray: $0] }
                .padding(.vertical, gap)
            layers(run, width: width, turn: cardTurn, phase: phase) { card, action in
                stepCard(card, action, width: width, compact: compact).id(action.id)
            }
            .padding(.horizontal, width * 0.073)
            status(run, count: count, inFlight: hit < 1, width: width)
                .padding(.horizontal, width * 0.085).padding(.top, 12)
        }
        .overlayPreferenceValue(FlightPoints.self) { anchors in
            if hit < 1, let tray = anchors[.tray], let target = anchors[.target] {
                GeometryReader { geo in
                    let source = geo[tray]
                    let destination = geo[target]
                    FlyingPebble(start: CGPoint(x: source.midX + source.width * 0.066,
                                                y: source.minY + source.height * 0.29),
                                 end: CGPoint(x: destination.midX, y: destination.midY), phase: hit)
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    private func taskTitle(_ run: Journey, _ step: Step, compact: Bool) -> some View {
        let runs = store.data.runs.filter { $0.id == run.id || (!$0.finished && !$0.retired) }
        let many = runs.count > 1
        let index = runs.firstIndex { $0.id == run.id } ?? 0
        return HStack(spacing: 0) {
            if many {
                Button { switchRun(-1, run: run) } label: { arrow("chevron.left", tr("上一件")) }
                    .accessibilityIdentifier("task.previous")
            }
            Menu {
                Button { edit(run) } label: { Label(tr("编辑步骤"), systemImage: "pencil") }
                if !run.done.isEmpty, store.lastSplit?.matches(run) == true {
                    Button { store.undo(run) } label: {
                        Label(tr("撤销上次完成"), systemImage: "arrow.uturn.backward.circle")
                    }.accessibilityIdentifier("undo")
                }
                if let last = store.data.lastCompletion {
                    Button { store.path.append(.done(last)) } label: {
                        Label(tr("查看完成卡"), systemImage: "rectangle.portrait.on.rectangle.portrait")
                    }
                }
                Button {
                    var single = run.remaining
                    single.steps = [step]
                    store.path.append(.card(single))
                } label: { Label(tr("分享这一步"), systemImage: "paperplane") }
                Button { store.path.append(.card(run.plan)) } label: { Label(tr("分享步骤卡"), systemImage: "square.and.arrow.up") }
                Button { store.saveRoutine(run.plan) } label: { Label(tr("存为固定流程"), systemImage: "repeat") }
                Button { store.saveTemplate(run.plan.copy()) } label: { Label(tr("存为我的模板"), systemImage: "square.stack") }
                ForEach(runs) { other in
                    Button { choose(other, backward: (runs.firstIndex(of: other) ?? index) < index) } label: {
                        Label(other.title, systemImage: run.id == other.id ? "checkmark.circle.fill" : "circle")
                    }
                }
            } label: {
                title(run.title, size: heading * (compact ? 0.88 : 1))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.ink)
                    .overlay(alignment: .trailing) {
                        VStack(spacing: 3) {
                            if many {
                                Text(verbatim: "\(index + 1)/\(runs.count)").monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: 34)
                            }
                            Image(systemName: "chevron.down").accessibilityHidden(true)
                        }
                        .font(.caption2.bold()).foregroundStyle(Palette.soft).offset(x: many ? 38 : 17)
                    }
                    .padding(.horizontal, many ? 39 : 20).frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .menuIndicator(.hidden)
            if many {
                Button { switchRun(1, run: run) } label: { arrow("chevron.right", tr("下一件")) }
                    .accessibilityIdentifier("task.next")
            }
        }
        .font(.subheadline.bold()).foregroundStyle(Palette.umber).padding(.horizontal, 12)
    }

    private func title(_ text: String, size: CGFloat) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(text).font(.system(size: size, weight: .bold)).fixedSize()
            Text(text).font(.system(size: size * 0.82, weight: .bold)).fixedSize()
            Text(text).font(.system(size: size, weight: .bold)).lineLimit(2).minimumScaleFactor(0.68)
        }
    }

    private func stepCard(_ run: Journey, _ step: Step, width: CGFloat, compact: Bool) -> some View {
        VStack(spacing: 0) {
            Text(tr("现在这一步")).font(.title3.bold()).foregroundStyle(Palette.umber)
                .padding(.bottom, compact ? 0 : 5)
            Button { edit(run) } label: {
                Text(step.title)
                    .font(.system(size: stepSize * (compact ? 0.92 : 1), weight: .semibold))
                    .foregroundStyle(Palette.actionText).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint(tr("编辑步骤"))
            .accessibilityIdentifier("edit.step")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { stepTools(run, step) }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 0) { stepTools(run, step) }
            }.font(.subheadline.weight(.medium))
            Button { store.knock(run, reduce: reduce) } label: {
                Text(tr("敲掉它")).font(.title2.bold())
            }
            .buttonStyle(MainAction()).accessibilityIdentifier("knock")
            .padding(.top, compact ? 0 : 5)
            HStack(spacing: 12) {
                Button { store.skip(run) } label: {
                    Text(tr("跳过"))
                }.disabled(run.steps.count < 2).accessibilityIdentifier("skip")
                Button { focus(run, 120) } label: {
                    Text(tr("先做两分钟"))
                }.accessibilityIdentifier("focus.two")
            }
            .buttonStyle(PaperAction())
            .padding(.top, compact ? 9 : 13)
        }
        .padding(.horizontal, width * 0.056)
        .padding(.top, compact ? 12 : 19)
        .padding(.bottom, compact ? 14 : 18)
        .background { PaperSurface(radius: min(48, width * 0.105), stacked: true) }
    }

    @ViewBuilder private func stepTools(_ run: Journey, _ step: Step) -> some View {
        Button { focus(run, step.minutes * 60) } label: {
            Label(fmt("约 %d 分钟", step.minutes), systemImage: "clock")
                .foregroundStyle(Palette.soft).frame(minHeight: 44).contentShape(Rectangle())
        }.accessibilityHint(tr("专注计时"))
        Button { store.beginSplit(run) } label: {
            Label(tr("再拆小"), systemImage: "list.bullet.indent")
                .foregroundStyle(store.accent).frame(minHeight: 44).contentShape(Rectangle())
        }.accessibilityIdentifier("split.open")
    }

    private func status(_ run: Journey, count: Int, inFlight: Bool, width: CGFloat) -> some View {
        let receipt = store.lastSplit.flatMap { $0.matches(run) ? $0 : nil }
        let wrap = receipt != nil || width < 355 || typeSize > .xLarge || (run.total > 7 && width < 440)
        let layout = wrap ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ProgressStones(slots: ProgressSlots(done: count, total: run.total, inFlight: inFlight))
            HStack(spacing: 10) {
                if !wrap { Spacer(minLength: 0) }
                Text(fmt("还剩 %d 步", run.total - count))
                if let receipt {
                    Button { store.undoSplit(receipt) } label: {
                        Label(tr("撤回拆分"), systemImage: "arrow.uturn.backward").frame(minHeight: 44)
                    }.accessibilityIdentifier("split.undo")
                } else if count > 0 {
                    Button { store.undo(run) } label: {
                        Label(tr("撤销"), systemImage: "arrow.uturn.backward").frame(minHeight: 44)
                    }.accessibilityIdentifier("undo")
                }
            }
        }
        .font(.footnote.weight(.semibold)).foregroundStyle(Palette.ink).frame(minHeight: 44)
    }

    private func arrow(_ name: String, _ label: String) -> some View {
        Image(systemName: name).frame(width: 44, height: 44).contentShape(Rectangle()).accessibilityLabel(label)
    }
    private func edit(_ run: Journey) { store.path.append(.editor(run.remaining, .active(run.id, run.revision))) }
    private func focus(_ run: Journey, _ seconds: Int) { store.path.append(.focus(run.id, run.revision, seconds)) }
}

private struct TurningStack: Layout {
    let phase: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let fit = ProposedViewSize(width: proposal.width, height: nil)
        guard let first = subviews.first else { return .zero }
        let next = first.sizeThatFits(fit)
        guard subviews.count == 2 else { return next }
        let old = subviews[1].sizeThatFits(fit)
        let ease = HomeTurn.eased(phase)
        return CGSize(width: next.width, height: old.height + (next.height - old.height) * ease)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            view.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                       proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

private extension View {
    func placed(_ pose: HomePose, width: CGFloat) -> some View {
        scaleEffect(pose.scale)
            .rotationEffect(.degrees(pose.degrees))
            .offset(x: width * pose.x, y: pose.y)
            .opacity(pose.opacity)
            .zIndex(pose.zIndex)
    }
}

private enum FlightMark { case tray, target }

private struct FlightPoints: PreferenceKey {
    static let defaultValue: [FlightMark: Anchor<CGRect>] = [:]
    static func reduce(value: inout [FlightMark: Anchor<CGRect>], nextValue: () -> [FlightMark: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

private struct FlyingPebble: View {
    let start: CGPoint
    let end: CGPoint
    let phase: CGFloat

    var body: some View {
        let pose = PebblePose(from: start, to: end, phase: phase)
        PebbleView().frame(width: pose.size, height: pose.size)
            .rotationEffect(.degrees(pose.degrees)).position(pose.center)
    }
}

private struct ProgressStones: View {
    let slots: ProgressSlots
    @EnvironmentObject private var store: StepsStore
    var body: some View {
        HStack(spacing: 4) {
            ForEach(slots.indices, id: \.self) { n in
                if n < slots.done {
                    Color.clear
                        .frame(width: PebblePose.slotSize, height: PebblePose.slotSize)
                        .overlay { if slots.showsStone(n) { PebbleView() } }
                        .anchorPreference(key: FlightPoints.self, value: .bounds) { slots.isTarget(n) ? [.target: $0] : [:] }
                } else {
                    Capsule().fill(store.accent.opacity(n == slots.done ? 1 : 0.28))
                        .frame(width: n == slots.done ? 16 : 8, height: 8)
                }
            }
        }.accessibilityHidden(true)
    }
}

extension StepsData {
    var homeChoices: [Plan] {
        let plans = visible
        var ordered: [Plan] = []
        for key in recent + ["desk", "dishes", "reply", "wake", "report", "water"] {
            if !ordered.contains(where: { $0.id == key }), let plan = plans.first(where: { $0.id == key }) {
                ordered.append(plan)
                if ordered.count == 6 { return ordered }
            }
        }
        for plan in plans where !ordered.contains(where: { $0.id == plan.id }) {
            ordered.append(plan)
            if ordered.count == 6 { break }
        }
        return ordered
    }
}

private struct WelcomeView: View {
    let today: Int
    @EnvironmentObject private var store: StepsStore
    private var recentCompletion: Journey? {
        let day = Day.key(store.now)
        return store.data.runs.filter { $0.finished && $0.done.last?.day == day }
            .max { ($0.done.last?.date ?? .distantPast) < ($1.done.last?.date ?? .distantPast) }
    }
    var body: some View {
        VStack(spacing: 18) {
            BoulderView(progress: today == 0 ? 0 : 1, sleeping: today == 0)
                .frame(maxWidth: 430)
            Text(today == 0 ? tr("挑一件做不动的事") : fmt("今天敲了 %d 步", today))
                .font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
            if let routine = store.data.routines.first {
                Button { store.start(routine.plan, routine: routine.id) } label: {
                    Label(routine.plan.title, systemImage: "repeat").compactAction()
                }
            }
            if let last = recentCompletion {
                Button { store.path.append(.done(last.id)) } label: {
                    Label(tr("查看完成卡"), systemImage: "rectangle.portrait.on.rectangle.portrait").compactAction()
                }
            }
            CategoryStrip(selected: nil) { category in store.path.append(.library(category)) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 142), spacing: 10)], spacing: 10) {
                ForEach(store.data.homeChoices) { plan in
                    Button { store.path.append(.editor(plan, .preview)) } label: {
                        HStack(spacing: 7) {
                            CategoryIcon(category: plan.category)
                            Text(plan.title).font(.subheadline.bold()).foregroundStyle(Palette.ink)
                                .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8)
                            Spacer(minLength: 1)
                        }.paperCard(10)
                    }.accessibilityIdentifier("template." + plan.id)
                }
            }
            Button { store.path.append(.compose) } label: {
                Label(tr("自己写一件事"), systemImage: "pencil.line")
            }.buttonStyle(MainAction())
            Button { store.home(.library) } label: {
                Label(fmt("浏览 %d 个内置模板", Catalog.all.count), systemImage: "square.grid.2x2").compactAction()
            }
        }
    }
}
