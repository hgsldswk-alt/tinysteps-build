import SwiftUI
import UniformTypeIdentifiers

enum PosterContent {
    case steps(Plan), done(Journey), garden(MonthReport), report(MonthReport)
    var title: String {
        switch self {
        case .steps(let plan): return plan.steps.count == 1 ? tr("分享这一步") : tr("分享步骤卡")
        case .done: return tr("分享完成卡")
        case .garden: return tr("导出石庭图")
        case .report: return tr("分享月回顾")
        }
    }
    var scale: CGFloat {
        if case .steps(let plan) = self {
            let lines = plan.steps.reduce(0) { $0 + 1 + $1.title.count / 10 }
            return min(3, 11500 / (720 + CGFloat(lines) * 37))
        }
        return 3
    }
}

struct PosterView: View {
    let content: PosterContent
    @EnvironmentObject private var store: StepsStore
    @State private var bitmap: UIImage?
    @State private var failed = false
    @State private var exported: ExportFile?
    @State private var saving = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let bitmap {
                    Image(uiImage: bitmap).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                        .shadow(color: Palette.soil.opacity(0.23), radius: 14, x: 1, y: 8)
                        .accessibilityLabel(content.title).accessibilityIdentifier("poster.preview")
                } else if failed {
                    Button(tr("重新生成")) { render() }.compactAction()
                } else { ProgressView().frame(minHeight: 300) }
            }.pageWidth(440)
        }
        .navigationTitle(content.title)
        .safeAreaInset(edge: .bottom) {
            if let bitmap {
                let picture = Image(uiImage: bitmap)
                ShareLink(item: picture, message: Text(tr("从小小的一步开始。") + " " + tr("#一小步 #我的石庭")),
                          preview: SharePreview(content.title, image: picture)) {
                    Label(tr("分享图片"), systemImage: "square.and.arrow.up")
                }.buttonStyle(MainAction()).accessibilityIdentifier("poster.share")
                    .pageWidth(440).background(Palette.paper)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard let bytes = bitmap?.pngData() else { store.alert = tr("图片保存失败，请重试。"); return }
                    exported = ExportFile(data: bytes)
                    saving = true
                } label: {
                    Image(systemName: "arrow.down.to.line").accessibilityLabel(tr("存到文件"))
                }.disabled(bitmap == nil)
            }
        }
        .fileExporter(isPresented: $saving, document: exported, contentType: .png,
                      defaultFilename: "TinySteps-" + Day.key(store.now)) { result in
            if case .failure(let error) = result { store.report(error) }
            exported = nil
        }
        .task { render() }
    }

    @MainActor private func render() {
        ArtCache.prepareForExport()
        let theme = store.pro ? store.data.theme : 0
        let poster = PrintedCard(content: content, theme: theme)
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large)
            .fontDesign(.rounded)
        let renderer = ImageRenderer(content: poster)
        renderer.proposedSize = ProposedViewSize(width: 360, height: nil)
        renderer.scale = content.scale
        renderer.isOpaque = true
        bitmap = renderer.uiImage
        failed = bitmap == nil
    }
}

private struct PrintedCard: View {
    let content: PosterContent
    let theme: Int
    private var accent: Color { Palette.tint(theme) }
    var body: some View {
        VStack(spacing: 16) {
            header
            switch content {
            case .steps(let plan): checklist(plan)
            case .done(let run): completion(run)
            case .garden(let report): landscape(report)
            case .report(let report):
                Text(Day.label(report.date)).font(.title.bold())
                ReportNumbers(report: report, accent: accent)
                CalendarGrid(report: report, accent: accent).paperCard(14)
            }
            VStack(spacing: 4) {
                Text(tr("从小小的一步开始。")).font(.footnote.bold())
                Text(tr("#一小步 #我的石庭")).font(.caption.weight(.medium))
            }.padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 18).padding(.vertical, 22)
        .frame(width: 360).frame(minHeight: 450)
        .background { ArtFill("LinenDesk").overlay(Palette.paper.opacity(0.25)) }
        .background(Palette.paper)
    }

    private var header: some View {
        HStack(spacing: 6) {
            PebbleView().frame(width: 32, height: 30)
            Text(tr("一小步")).font(.headline)
        }
    }
    private func checklist(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 7) {
                    Text(plan.title).font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                    Text(fmt("%d 步 · %d 分钟", plan.steps.count, plan.minutes)).font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: 0)
                CairnView(count: min(4,plan.steps.count), animate: false).frame(width: 112, height: 78)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(plan.steps.indices, id: \.self) { i in
                    let step = plan.steps[i]
                    if i > 0 { Divider() }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(String(i + 1)).font(.caption.bold()).foregroundStyle(accent)
                            .frame(width: 25, height: 25).background(accent.opacity(0.12), in: Circle())
                        Text(step.title).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 1)
                        Text(fmt("%d 分钟", step.minutes)).font(.caption).foregroundStyle(Palette.soft).fixedSize()
                    }
                }
            }.paperCard(15)
        }.multilineTextAlignment(.leading)
    }

    private func completion(_ run: Journey) -> some View {
        VStack(spacing: 12) {
            Text(tr("这块石头搬走了")).font(.title.bold())
            CairnView(count: run.done.count, animate: false).frame(height: 184)
            VStack(spacing: 7) {
                Text(run.title).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                Text(fmt("敲掉 %d 步 · 用了 %d 分钟", run.total, run.elapsed)).font(.headline).foregroundStyle(accent)
                Text(run.done.last?.day ?? "").font(.caption).foregroundStyle(Palette.soft)
            }
            .frame(maxWidth: .infinity).padding(16)
            .background { PaperSurface(radius: 30, stacked: true) }
            .padding(.bottom, 10)
        }
    }
    private func landscape(_ report: MonthReport) -> some View {
        VStack(spacing: 12) {
            Text(Day.label(report.date)).font(.title.bold())
            GardenScene(pebbles: report.garden.pebbles, piles: report.garden.piles, items: report.garden.items)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .shadow(color: Palette.soil.opacity(0.28), radius: 8, x: 1, y: 6)
            Text(fmt("敲掉 %d 步", report.count) + "  ·  " + fmt("%d 座石堆", report.garden.piles))
                .font(.headline).foregroundStyle(accent)
                .frame(maxWidth: .infinity).paperCard(14)
        }
    }
}
