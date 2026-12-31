import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

enum QuickSplit {
    static var available: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }
    static func lines(_ input: String) -> [Step] {
        input.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty }
            .map { Step(title: $0, minutes: 2) }
    }
    static func five(_ title: String) -> [Step] {
        [
            Step(title: fmt("给“%@”腾出一点地方", String(title.prefix(40))), minutes: 1),
            Step(title: tr("把要用的第一样东西放到手边"), minutes: 1),
            Step(title: tr("挑最容易的一小块，先动手"), minutes: 2),
            Step(title: tr("再做一点，把手上这部分收尾"), minutes: 3),
            Step(title: tr("放回用过的东西，看看刚做好的部分"), minutes: 1)
        ]
    }

    static func suggest(_ title: String) async throws -> [Step] {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), available {
            let session = LanguageModelSession(instructions: tr("将用户的事情拆成三到八个能立即行动的小步骤。只输出动作，每行一个，不要编号、标题和解释。使用用户的语言。"))
            let answer = try await session.respond(to: title)
            let steps = lines(answer.content)
            guard (3...8).contains(steps.count), steps.allSatisfy({ $0.title.validLine }) else { throw Problem.invalid }
            return steps
        }
        #endif
        throw Problem.invalid
    }
}

struct ComposeView: View {
    @EnvironmentObject private var store: StepsStore
    @State private var title = ""
    @State private var category = Category.house
    @State private var draft = ""
    @State private var working = false
    @State private var failed = false
    @State private var request: Task<Void, Never>?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    CategoryIcon(category: category)
                    TextField(tr("事情名称"), text: $title).font(.title2.bold())
                }.paperCard().disabled(working)
                Picker(tr("类别"), selection: $category) {
                    ForEach(Category.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.menu).disabled(working)
                if QuickSplit.available && !failed {
                    Button {
                        let subject = title.trimmed
                        let group = category
                        working = true
                        request = Task { @MainActor in
                            defer { self.working = false }
                            do {
                                let steps = try await QuickSplit.suggest(subject)
                                guard !Task.isCancelled, self.title.trimmed == subject, self.category == group else { return }
                                self.preview(steps)
                            } catch { if !Task.isCancelled { self.failed = true } }
                        }
                    } label: {
                        if working { ProgressView() }
                        else { Label(tr("在设备上拆成小步骤"), systemImage: "sparkles") }
                    }.buttonStyle(MainAction()).disabled(!title.validLine || working)
                }
                if failed { Text(tr("这次没能拆开，试试手动写或通用五步法。")).foregroundStyle(Palette.soft) }
                Text(tr("手动快拆")).font(.title2.bold())
                TextField(tr("一行写一步就行"), text: $draft, axis: .vertical)
                    .lineLimit(5...16).paperCard().disabled(working)
                Button { preview(QuickSplit.lines(draft)) } label: {
                    Label(tr("预览步骤"), systemImage: "list.number")
                }.buttonStyle(MainAction()).disabled(!title.validLine || draft.trimmed.isEmpty || working)
                Button { preview(QuickSplit.five(title.trimmed)) } label: {
                    Label(tr("用通用五步法"), systemImage: "hand.raised.fill").compactAction()
                }.disabled(!title.validLine || working)
            }.pageWidth()
        }
        .navigationTitle(tr("自己写一件事")).scrollDismissesKeyboard(.interactively)
        .onDisappear { request?.cancel() }
    }
    private func preview(_ steps: [Step]) {
        let plan = Plan(id: UUID().uuidString, title: title.trimmed, category: category, steps: steps)
        do { try plan.validate(); store.path.append(.editor(plan, .preview)) }
        catch { store.report(error) }
    }
}

extension EditModeKind {
    func fullPlan(_ draft: Plan, in data: StepsData) throws -> Plan {
        guard case let .active(id, revision) = self else { return draft }
        guard let run = data.runs.first(where: { $0.id == id && $0.revision == revision }),
              !run.retired, !run.finished, draft.id == id.uuidString else { throw Problem.stale }
        var full = draft
        full.steps = run.done.map(\.step) + draft.steps
        return full
    }
}

struct EditorView: View {
    @EnvironmentObject private var store: StepsStore
    @State private var plan: Plan
    let mode: EditModeKind
    @State private var expanded: UUID?
    @State private var confirm = false
    @State private var confirmReload = false
    @FocusState private var typing: UUID?
    @State private var editMode = EditMode.inactive

    init(plan: Plan, mode: EditModeKind) {
        _plan = State(initialValue: plan)
        self.mode = mode
    }

    private var activeRun: Journey? {
        if case let .active(id, revision) = mode {
            return store.data.runs.first { $0.id == id && $0.revision == revision }
        }
        return nil
    }
    private var fullPlan: Plan? { try? mode.fullPlan(plan, in: store.data) }
    private var unchangedBuiltIn: Bool {
        mode == .preview && Catalog.all.contains { $0.id == plan.id } && store.data.library.contains(plan)
    }
    private var isSaved: Bool { store.data.library.contains { $0.id == plan.id } }
    private var valid: Bool {
        guard let fullPlan, !plan.steps.isEmpty else { return false }
        return (try? fullPlan.validate()) != nil
    }
    private var primary: String {
        switch mode {
        case .active, .routine: return tr("保存修改")
        case .preview, .imported: return tr("开始第一步")
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 10) {
                            TextField(tr("事情名称"), text: $plan.title, axis: .vertical)
                                .font(.title.bold()).foregroundStyle(Palette.ink)
                            PebbleView().frame(width: 50, height: 44)
                        }
                        HStack {
                            Picker(tr("类别"), selection: $plan.category) {
                                ForEach(Category.allCases) { Text($0.title).tag($0) }
                            }.labelsHidden().pickerStyle(.menu)
                            Spacer()
                            Text(fmt("%d 步 · %d 分钟", plan.steps.count, plan.minutes))
                                .font(.footnote.weight(.semibold)).foregroundStyle(Palette.soft)
                        }
                    }.padding(.vertical, 6)
                }.listRowBackground(Palette.panel)
                if fullPlan != nil && !valid {
                    Text(tr("请检查文件或步骤。每行最多 140 字，每件事可有 1–60 步。"))
                        .font(.footnote).foregroundStyle(Palette.soft).listRowBackground(Palette.panel)
                }
                Section {
                    ForEach(plan.steps) { step in
                        row(step).id(step.id)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) { delete(step.id) } label: { Label(tr("删除"), systemImage: "trash") }
                                Button { share(step) } label: { Label(tr("分享这一步"), systemImage: "square.and.arrow.up") }
                                    .tint(store.accent).disabled(fullPlan == nil || !step.title.validLine)
                            }
                    }
                    .onDelete { indices in plan.steps.remove(atOffsets: indices) }
                    .onMove { indices, index in plan.steps.move(fromOffsets: indices, toOffset: index) }
                    Button {
                        let s = Step(title: "", minutes: 2)
                        editMode = .inactive
                        plan.steps.append(s)
                        expanded = s.id
                        DispatchQueue.main.async {
                            proxy.scrollTo(s.id, anchor: .center)
                            self.typing = s.id
                        }
                    } label: {
                        Label(tr("加一步"), systemImage: "plus.circle.fill").frame(minHeight: 44)
                    }.disabled((fullPlan?.steps.count ?? 60) >= 60)
                } header: {
                    HStack {
                        Text(tr("点文字修改 · 左滑删除")).textCase(nil)
                        Spacer()
                        Button(editMode.isEditing ? tr("完成") : tr("拖动排序")) {
                            typing = nil
                            editMode = editMode.isEditing ? .inactive : .active
                        }.frame(minHeight: 44).textCase(nil)
                    }
                }.listRowBackground(Palette.panel)
                Section {
                    Button { store.saveRoutine(plan, mode: mode) } label: { Label(tr("存为固定流程"), systemImage: "repeat") }
                    Button { store.saveTemplate(plan, mode: mode) } label: {
                        Label(isSaved ? tr("更新模板") : tr("存为我的模板"), systemImage: "square.stack")
                    }.disabled(unchangedBuiltIn)
                    if case .active = mode {
                        Button(tr("暂时放下这件事"), role: .destructive) { confirm = true }
                    }
                }.disabled(!valid).listRowBackground(Palette.panel)
            }
            .environment(\.editMode, $editMode)
            .listSectionSpacing(14)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    if fullPlan == nil {
                        Text(tr("这一步已经变了，请查看最新进度。")).font(.footnote)
                        Button(tr("重新载入步骤")) { confirmReload = true }.frame(minHeight: 44)
                    } else {
                        Button { share() } label: { RoundIcon("square.and.arrow.up", tr("分享步骤卡")) }.disabled(!valid)
                        Button { submit() } label: {
                            Label(primary, systemImage: "checkmark.circle.fill")
                        }.buttonStyle(MainAction()).accessibilityIdentifier("steps.start").disabled(!valid)
                    }
                }.pageWidth()
                    .background { PaperSurface(radius: 0) }
            }
        }
        .onAppear { if case .active = mode { typing = plan.steps.first?.id } }
        .navigationTitle(mode == .imported ? tr("导入预览") : tr("编辑步骤"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if mode == .imported {
                    Button(tr("加入我的")) { store.saveTemplate(plan) }.disabled(!valid)
                } else if case .preview = mode {
                    Button(isSaved ? tr("更新模板") : tr("存为模板")) {
                        store.saveTemplate(plan)
                    }.disabled(!valid || unchangedBuiltIn)
                }
            }
        }
        .confirmationDialog(tr("放下后会保留已经敲掉的石子。"), isPresented: $confirm) {
            Button(tr("暂时放下这件事"), role: .destructive) {
                guard let run = activeRun else { store.report(Problem.stale); return }
                if store.commit({ try $0.retire(run) }) { store.home() }
            }
        }
        .confirmationDialog(tr("重新载入会放弃本页修改。"), isPresented: $confirmReload, titleVisibility: .visible) {
            Button(tr("重新载入步骤"), role: .destructive) { reloadDraft() }
            Button(tr("取消"), role: .cancel) {}
        }
    }

    @ViewBuilder private func row(_ step: Step) -> some View {
        if let i = plan.steps.firstIndex(where: { $0.id == step.id }) {
            let binding = Binding<Step>(
                get: { self.plan.steps.first { $0.id == step.id } ?? step },
                set: { next in
                    if let index = self.plan.steps.firstIndex(where: { $0.id == step.id }) { self.plan.steps[index] = next }
                })
            VStack(alignment: .leading) {
                HStack(spacing: 10) {
                    Text(String(i + 1)).font(.subheadline.bold()).foregroundStyle(store.accent)
                        .frame(width: 30, height: 30).background(store.accent.opacity(0.12), in: Circle())
                    TextField(tr("写一个小动作"), text: binding.title, axis: .vertical)
                        .font(.body.weight(.medium)).focused($typing, equals: step.id)
                    Button { expanded = expanded == step.id ? nil : step.id } label: {
                        Text(fmt("%d 分钟", step.minutes)).font(.caption.bold()).frame(minHeight: 44)
                    }.buttonStyle(.borderless)
                }
                if expanded == step.id {
                    HStack {
                        Stepper(fmt("%d 分钟", step.minutes), value: binding.minutes, in: 1...180)
                        Button { share(step) } label: { RoundIcon("square.and.arrow.up", tr("分享这一步")) }
                            .buttonStyle(.borderless).disabled(fullPlan == nil || !step.title.validLine)
                    }
                }
            }
        }
    }
    private func delete(_ id: UUID) { plan.steps.removeAll { $0.id == id } }
    private func reloadDraft() {
        guard case let .active(id, _) = mode else { return }
        store.reload()
        guard !store.unreadable, !store.path.isEmpty else { return }
        guard let run = store.data.active.first(where: { $0.id == id }) else { store.home(); return }
        plan = run.remaining
        store.path[store.path.count - 1] = .editor(plan, .active(id, run.revision))
    }
    private func share(_ step: Step? = nil) {
        if case .active = mode { store.reload() }
        guard !store.unreadable else { return }
        do {
            var full = try mode.fullPlan(plan, in: store.data)
            if let step { full.steps = [step] }
            try full.validate()
            store.path.append(.card(full))
        } catch { store.report(error) }
    }
    private func submit() {
        switch mode {
        case .preview, .imported: store.start(plan)
        case .active:
            guard let run = activeRun else { store.report(Problem.stale); return }
            if store.commit({ try $0.edit(run, remaining: plan) }) { store.home() }
        case .routine(let id):
            if store.commit({ data in
                guard let i = data.routines.firstIndex(where: { $0.id == id }) else { throw Problem.stale }
                data.routines[i].plan = plan
            }) { store.path.removeLast() }
        }
    }
}
