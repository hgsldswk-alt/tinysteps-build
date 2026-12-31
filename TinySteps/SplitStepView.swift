import SwiftUI

struct SplitStepView: View {
    let target: StepSplit
    @EnvironmentObject private var store: StepsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var draft = ""
    @State private var request: Task<Void, Never>?
    @State private var failed = false
    @State private var confirmExit = false

    private var current: Bool { store.data.current.flatMap { StepSplit($0) } == target }
    private var warningText: String? {
        if !current { return tr("这一步已经变了，请查看最新进度。") }
        switch target.preview(draft) {
        case .tooMany: return fmt("这次最多拆成 %d 步，请合并几行。", target.capacity)
        case .invalidLine: return tr("每行最多 140 字，请去掉特殊控制符。")
        default: return failed ? tr("这次没能拆开，可以直接写下小动作。") : nil
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    ArtImage("StoneCalm").frame(width: 54, height: 50).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(target.original.title).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                        Text(fmt("约 %d 分钟", target.original.minutes)).font(.subheadline).foregroundStyle(Palette.soft)
                    }
                }.accessibilityElement(children: .combine)
                Text(tr("只替换这一步。已经做完的、后面的步骤和原模板都不变。"))
                    .font(.subheadline).foregroundStyle(Palette.soft)
                if let warningText { warning(warningText) }
                entry
                switch target.preview(draft) {
                case .tooFew:
                    if !draft.trimmed.isEmpty && draft.trimmed.validLine && draft.trimmed != target.original.title {
                        Button { draft = draft.trimmed + "\n" + target.original.title } label: {
                            Label(tr("把原步骤接在后面"), systemImage: "plus")
                        }.buttonStyle(PaperAction()).disabled(!current)
                    }
                case .tooMany, .invalidLine:
                    EmptyView()
                case .ready(let parts):
                    preview(parts)
                }
            }
            .foregroundStyle(Palette.ink).pageWidth(520)
        }
        .navigationTitle(tr("再拆小"))
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(tr("取消")) {
                    if draft.trimmed.isEmpty { dismiss() } else { confirmExit = true }
                }.accessibilityIdentifier("split.cancel")
            }
        }
        .alert(tr("离开编辑页？"), isPresented: $confirmExit) {
            Button(tr("继续编辑"), role: .cancel) {}
            Button(tr("放弃此次拆分"), role: .destructive) { dismiss() }
        } message: { Text(tr("离开后，未保存的修改会丢失。")) }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: warningText) { _, message in
            if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        }
        .onDisappear { stopRequest() }
        .onChange(of: current) { _, valid in if !valid { stopRequest() } }
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(fmt("写下 2–%d 个小动作，每行一个", target.capacity)).font(.headline)
            TextEditor(text: $draft)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 124, maxHeight: 230)
                .padding(6)
                .background(Palette.paper.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel(tr("一行写一步就行"))
                .accessibilityIdentifier("split.input")
                .onChange(of: draft) { _, _ in stopRequest(); failed = false }
            if current, draft.isEmpty, target.capacity >= 3, QuickSplit.available {
                Button { suggest() } label: {
                    if request != nil { ProgressView() }
                    else { Label(tr("在设备上拆成小步骤"), systemImage: "sparkles") }
                }.buttonStyle(PaperAction()).disabled(request != nil)
            }
        }.paperCard()
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle").foregroundStyle(Palette.umber)
    }

    private func preview(_ parts: [StepSplit.Part]) -> some View {
        let minutes = parts.reduce(0) { $0 + $1.minutes }
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text(fmt("%d 步 · %d 分钟", parts.count, minutes)).font(.headline)
                if minutes > target.original.minutes {
                    Text(fmt("每步至少 1 分钟，预计多 %d 分钟。", minutes - target.original.minutes))
                        .font(.subheadline).foregroundStyle(Palette.umber)
                }
                ForEach(parts.indices, id: \.self) { i in
                    let part = parts[i]
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(String(i + 1)).font(.headline).foregroundStyle(store.accent)
                        Text(part.title).frame(maxWidth: .infinity, alignment: .leading)
                        Text(fmt("%d 分钟", part.minutes)).font(.footnote).foregroundStyle(Palette.soft)
                    }.accessibilityElement(children: .combine)
                }
            }.paperCard().animation(reduce ? nil : .easeOut(duration: 0.18), value: parts.count)
            Button { store.applySplit(target, text: draft) } label: {
                Text(tr("用这些小步骤"))
            }.buttonStyle(MainAction()).disabled(!current || store.busy).accessibilityIdentifier("split.apply")
        }
    }

    private func stopRequest() {
        request?.cancel()
        request = nil
    }

    private func suggest() {
        guard request == nil, current, draft.isEmpty else { return }
        failed = false
        request = Task { @MainActor in
            defer { if !Task.isCancelled { request = nil } }
            do {
                let suggestions = try await QuickSplit.suggest(target.original.title)
                guard !Task.isCancelled, draft.isEmpty, current else { return }
                draft = suggestions.map(\.title).joined(separator: "\n")
            } catch { if !Task.isCancelled { failed = true } }
        }
    }
}
