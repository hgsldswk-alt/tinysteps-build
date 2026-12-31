import SwiftUI
import UniformTypeIdentifiers

struct CategoryStrip: View {
    let selected: Category?
    let select: (Category?) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(nil)
                ForEach(Category.allCases) { c in chip(c) }
            }
        }.scrollClipDisabled()
    }
    private func chip(_ category: Category?) -> some View {
        Button { select(category) } label: {
            Label(category?.title ?? tr("全部"), systemImage: category?.icon ?? "square.grid.2x2")
                .font(.subheadline.weight(.semibold)).padding(.horizontal, 13)
                .frame(minHeight: 44)
                .foregroundStyle(selected == category ? Palette.panel : Palette.ink)
                .background(selected == category ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.panel), in: Capsule())
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject private var store: StepsStore
    @State private var category: Category?
    @State private var query = ""
    @State private var importing = false
    @State private var deleting: Plan?
    init(category: Category?) { _category = State(initialValue: category) }

    private var matches: [Plan] {
        store.data.visible.filter { plan in
            (category == nil || category == plan.category) &&
            (query.trimmed.isEmpty || plan.title.localizedStandardContains(query.trimmed) ||
             plan.steps.contains { $0.title.localizedStandardContains(query.trimmed) })
        }
    }
    var body: some View {
        let plans = matches
        let recent = store.data.recent.compactMap { id in plans.first { $0.id == id } }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 15) {
                PageTitle(title: tr("模板库")) {
                    Menu {
                        Button { importing = true } label: { Label(tr("导入模板"), systemImage: "square.and.arrow.down") }
                        Button { pasteCode() } label: { Label(tr("粘贴模板口令"), systemImage: "doc.on.clipboard") }
                        Button { store.path.append(.hidden) } label: { Label(tr("已隐藏的模板"), systemImage: "eye.slash") }
                        Button { store.path.append(.routines) } label: { Label(tr("固定流程"), systemImage: "repeat") }
                    } label: { RoundIcon("ellipsis", tr("管理模板")) }
                }
                Button { store.path.append(.compose) } label: {
                    HStack(spacing: 14) {
                        ArtImage("StoneHappy").frame(width: 66, height: 62)
                            .shadow(color: Palette.soil.opacity(0.23), radius: 4, x: 3, y: 4)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr("自己写一件事")).font(.headline)
                            Text(fmt("也可直接用 %d 个离线模板", Catalog.all.count))
                                .font(.caption).foregroundStyle(Palette.soft)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(store.accent)
                    }
                    .foregroundStyle(Palette.ink).multilineTextAlignment(.leading).padding(15)
                    .background { PaperSurface(radius: 26, stacked: true) }
                    .padding(.bottom, 9)
                }.accessibilityIdentifier("compose")
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField(tr("搜索事情或步骤"), text: $query)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    }
                }.padding(.horizontal, 16).frame(minHeight: 48).background { PaperSurface() }
                CategoryStrip(selected: category) { category = $0 }
                if query.isEmpty && !recent.isEmpty {
                    Text(tr("最近用过")).font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(recent) { plan in
                                Button { store.path.append(.editor(plan, .preview)) } label: {
                                    Label(plan.title, systemImage: plan.category.icon).compactAction()
                                }
                            }
                        }
                    }
                }
                if plans.isEmpty {
                    ContentUnavailableView(tr("没找到合适的模板"), systemImage: "magnifyingglass")
                }
                let mine = plans.filter { UUID(uuidString: $0.id) != nil }
                if !mine.isEmpty {
                    Text(tr("我的模板")).font(.headline)
                    ForEach(mine) { row($0, custom: true) }
                }
                ForEach(Category.allCases) { c in
                    let section = plans.filter { $0.category == c && UUID(uuidString: $0.id) == nil }
                    if !section.isEmpty {
                        Text(c.title).font(.headline).padding(.top, 3)
                        ForEach(section) { row($0, custom: false) }
                    }
                }
            }.pageWidth(680)
        }
        .scrollDismissesKeyboard(.interactively)
        .marker("library.list")
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(exportedAs: "com.hgsldswk.tinysteps.plan", conformingTo: .json), .json]) {
            do { store.importTemplate(try $0.get()) } catch { store.report(error) }
        }
        .confirmationDialog(tr("删除这个模板？"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { plan in
            Button(tr("删除"), role: .destructive) {
                store.commit {
                    $0.custom.removeAll { $0.id == plan.id }
                    $0.recent.removeAll { $0 == plan.id }
                }
            }
        }
    }

    private func copyCode(_ plan: Plan) {
        guard store.pro else { store.showPlus(); return }
        do {
            UIPasteboard.general.string = try Transfer.code(plan)
            store.alert = tr("口令已复制，可以发给朋友了。")
        } catch { store.report(error) }
    }

    private func pasteCode() {
        do {
            let plan = try Transfer.fromCode(UIPasteboard.general.string ?? "")
            store.path.append(.editor(plan, .imported))
        } catch { store.report(error) }
    }

    private func row(_ plan: Plan, custom: Bool) -> some View {
        HStack {
            PlanRow(plan: plan)
            if custom { TemplateShare(plan: plan) }
            Menu {
                Button { store.path.append(.editor(plan, .preview)) } label: { Label(tr("编辑步骤"), systemImage: "pencil") }
                Button { store.path.append(.card(plan)) } label: { Label(tr("分享步骤卡"), systemImage: "square.and.arrow.up") }
                Button { store.saveRoutine(plan) } label: { Label(tr("存为固定流程"), systemImage: "repeat") }
                if custom {
                    Button { copyCode(plan) } label: { Label(tr("复制模板口令"), systemImage: "doc.on.doc") }
                    Button(role: .destructive) { deleting = plan } label: { Label(tr("删除"), systemImage: "trash") }
                } else {
                    if store.data.overrides.contains(where: { $0.id == plan.id }) {
                        Button(tr("恢复原版")) { store.commit { $0.overrides.removeAll { $0.id == plan.id } } }
                    }
                    Button { store.commit { $0.hidden.insert(plan.id) } } label: { Label(tr("隐藏"), systemImage: "eye.slash") }
                }
            } label: { Image(systemName: "ellipsis").frame(width: 36, height: 44).accessibilityLabel(tr("管理模板")) }
        }.paperCard(12)
    }
}

struct HiddenView: View {
    @EnvironmentObject private var store: StepsStore
    var body: some View {
        List {
            ForEach(store.data.library.filter { store.data.hidden.contains($0.id) }) { plan in
                HStack {
                    CategoryIcon(category: plan.category)
                    Text(plan.title)
                    Spacer()
                    Button(tr("显示")) { store.commit { $0.hidden.remove(plan.id) } }
                }
            }
        }.scrollContentBackground(.hidden).navigationTitle(tr("已隐藏的模板"))
            .overlay { if store.data.hidden.isEmpty { ContentUnavailableView(tr("没有隐藏的模板"), systemImage: "eye") } }
    }
}

struct RoutinesView: View {
    @EnvironmentObject private var store: StepsStore
    @State private var deleting: Routine?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.data.routines.isEmpty {
                    BoulderView(progress: 0.5).frame(height: 175)
                    Text(tr("打开任一模板，点“存为固定流程”，以后就能一键开始。"))
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
                ForEach(store.data.routines) { routine in
                    VStack(spacing: 14) {
                        HStack {
                            CategoryIcon(category: routine.plan.category)
                            Text(routine.plan.title).font(.title3.bold())
                            Spacer()
                            Menu {
                                Button(tr("编辑步骤")) { store.path.append(.editor(routine.plan, .routine(routine.id))) }
                                Button(tr("分享步骤卡")) { store.path.append(.card(routine.plan)) }
                                Button(tr("删除"), role: .destructive) { deleting = routine }
                            } label: { RoundIcon("ellipsis", tr("管理流程")) }
                        }
                        ReminderRow(routineID: routine.id)
                        Button { store.start(routine.plan, routine: routine.id) } label: {
                            Label(tr("开始这一遍"), systemImage: "play.fill")
                        }.buttonStyle(MainAction())
                    }.paperCard()
                }
                Button { store.path.append(.library(nil)) } label: { Label(tr("挑一个模板"), systemImage: "plus").compactAction() }
            }.pageWidth()
        }.navigationTitle(tr("固定流程"))
            .confirmationDialog(tr("删除这个流程？"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                presenting: deleting) { routine in
                Button(tr("删除"), role: .destructive) { store.commit { $0.deleteRoutine(routine.id) } }
            }
    }
}
