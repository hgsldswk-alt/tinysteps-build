import SwiftUI
import UniformTypeIdentifiers
import CoreTransferable

struct SharedTemplate: Transferable {
    let plan: Plan
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: UTType(exportedAs: "com.hgsldswk.tinysteps.plan", conformingTo: .json)) { (value: SharedTemplate) in
            try Transfer.template(value.plan)
        }.suggestedFileName("TinySteps.tinysteps")
    }
}

struct TemplateShare: View {
    @EnvironmentObject private var store: StepsStore
    let plan: Plan
    var body: some View {
        if store.pro {
            ShareLink(item: SharedTemplate(plan: plan), preview: SharePreview(plan.title, image: Image(systemName: "list.number"))) {
                RoundIcon("square.and.arrow.up", tr("导出模板"))
            }
        } else {
            Button { store.showPlus() } label: { RoundIcon("square.and.arrow.up", tr("导出模板")) }
        }
    }
}

struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .png] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw Problem.file }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct FilesView: View {
    @EnvironmentObject private var store: StepsStore
    let recovering: Bool
    @State private var importing = false
    @State private var exporting = false
    @State private var type = UTType.json
    @State private var file: ExportFile?
    @State private var backups: [URL] = []
    @State private var pending: StepsData?
    @State private var revision: UUID?
    @State private var confirming = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if recovering {
                    BoulderView(progress: 0).frame(height: 150)
                    Text(tr("无法读取数据。原文件已保留，可从备份恢复。")).font(.headline)
                    Button(tr("重新读取")) { store.activate() }.compactAction()
                }
                VStack(alignment: .leading, spacing: 10) {
                    if !recovering {
                        Button { export(csv: false) } label: { Label(tr("导出备份"), systemImage: "square.and.arrow.up") }
                        Divider()
                        Button { export(csv: true) } label: { Label(tr("导出 CSV"), systemImage: "tablecells") }
                        Divider()
                    }
                    Button { importing = true } label: { Label(tr("导入备份"), systemImage: "square.and.arrow.down") }
                }.buttonStyle(.bordered).frame(maxWidth: .infinity, alignment: .leading).paperCard()
                Text(tr("本机备份")).font(.headline)
                Text(tr("每天保留一份，最多七份。恢复会替换现有内容，不会改变购买状态。"))
                    .font(.footnote).foregroundStyle(Palette.soft)
                if backups.isEmpty { Text(tr("还没有本机备份")).foregroundStyle(Palette.soft) }
                ForEach(backups, id: \.self) { url in
                    Button {
                        do { prepare(try Vault.shared.saved(url)) } catch { store.report(error) }
                    } label: {
                        HStack {
                            Label(url.lastPathComponent == "before-restore.json" ? tr("上次恢复前的副本") : url.deletingPathExtension().lastPathComponent,
                                  systemImage: "clock.arrow.circlepath")
                            Spacer()
                            Text(tr("恢复"))
                        }.paperCard()
                    }
                }
            }.pageWidth()
        }.navigationTitle(tr("备份与导出"))
            .onAppear { load() }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let bytes = try Transfer.read(url, limit: Transfer.backupLimit)
                    prepare(try Transfer.decode(bytes))
                } catch { store.report(error) }
            }
            .fileExporter(isPresented: $exporting, document: file, contentType: type,
                          defaultFilename: "TinySteps-" + Day.key(store.now)) { result in
                if case .failure(let error) = result { store.report(error) }
                file = nil
            }
            .confirmationDialog(tr("用备份替换当前数据？"), isPresented: $confirming, titleVisibility: .visible) {
                Button(tr("恢复"), role: .destructive) { restore() }
                Button(tr("取消"), role: .cancel) { pending = nil }
            } message: {
                if let pending { Text(fmt("备份中有 %d 件事、%d 步记录", pending.runs.count, pending.totalSteps)) }
            }
    }

    private func load() {
        guard !store.isDemo else { return }
        do {
            backups = try Vault.shared.backups()
            if let safety = try Vault.shared.safetyCopy() { backups.insert(safety, at: 0) }
        }
        catch { store.report(error) }
    }
    private func export(csv: Bool) {
        do {
            let value = try (store.isDemo ? store.data : Vault.shared.read())
            let bytes = try (csv ? Transfer.csv(value) : Transfer.backup(value))
            type = csv ? .commaSeparatedText : .json
            file = ExportFile(data: bytes)
            exporting = true
        } catch { store.report(error) }
    }
    private func prepare(_ value: StepsData) {
        pending = value
        revision = recovering ? nil : store.data.version
        confirming = true
    }
    private func restore() {
        guard let pending else { return }
        do {
            let restored = try (store.isDemo ? pending : Vault.shared.restore(pending, replacing: revision))
            store.data = restored
            store.unreadable = false
            store.home()
            if !store.isDemo { Task { await store.refreshReminderAuthorization() } }
            store.sync(restored: true)
            store.alert = tr("备份已恢复")
        } catch { store.report(error); store.reload() }
    }
}
