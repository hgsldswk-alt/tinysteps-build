import Foundation
import Darwin

extension StepsData {
    func validate() throws {
        func unique<T: Hashable>(_ values: [T]) -> Bool { Set(values).count == values.count }
        func timeOK(_ minute: Int?) -> Bool { minute.map { (0..<1440).contains($0) } ?? true }
        let ids = Set(Catalog.all.map(\.id))
        guard schema == 1, timeOK(reminder), (0...3).contains(theme),
              unique(runs.map(\.id)), unique(routines.map(\.id)),
              unique(custom.map(\.id)), unique(overrides.map(\.id)),
              custom.allSatisfy({ UUID(uuidString: $0.id) != nil }),
              overrides.allSatisfy({ ids.contains($0.id) }), hidden.isSubset(of: ids),
              recent.count <= 8, unique(recent), recent.allSatisfy({ $0.utf8.count <= 100 }),
              lastCompletion.map({ id in runs.contains { $0.id == id && $0.finished } }) ?? true,
              focusedID.map({ id in active.contains { $0.id == id } }) ?? true
        else { throw Problem.invalid }
        for plan in custom { try plan.validate() }
        for plan in overrides { try plan.validate() }
        for routine in routines {
            try routine.plan.validate()
            guard timeOK(routine.reminder) else { throw Problem.invalid }
        }
        var checked = Set<String>()
        for run in runs {
            try run.plan.validate()
            guard run.started >= .distantPast, run.started <= .distantFuture,
                  !run.retired || !run.steps.isEmpty else { throw Problem.invalid }
            for mark in run.done {
                guard mark.date >= .distantPast, mark.date <= .distantFuture else { throw Problem.invalid }
                if checked.insert(mark.day).inserted && Day.parse(mark.day) == nil { throw Problem.invalid }
            }
        }
        for (month, decorations) in gardens {
            guard Day.parse(month + "-01") != nil, unique(decorations.map(\.id)),
                  decorations.allSatisfy({ Scenery.kinds.contains($0.id) &&
                      (0...1).contains($0.x) && (0...1).contains($0.y) }) else { throw Problem.invalid }
        }
    }
}

enum Transfer {
    static let planLimit = 128 * 1024
    static let backupLimit = 32 * 1024 * 1024
    private struct TemplateFile: Codable {
        var format: String
        var plan: Plan
    }

    private enum Marker: String, CodingKey { case schema, format, plan }
    private enum LibraryField: String, CodingKey {
        case runs, routines, reminder, gardens, custom, overrides, hidden, recent, focusedID, lastCompletion, theme, haptics
    }
    private struct Document<Value: Decodable>: Decodable {
        let value: Value

        init(from decoder: Decoder) throws {
            let root = try decoder.container(keyedBy: Marker.self)
            if root.contains(.schema) && (root.contains(.format) || root.contains(.plan)) {
                throw Problem.file
            }
            if root.contains(.format) || root.contains(.plan) {
                let fields = try decoder.container(keyedBy: LibraryField.self)
                guard fields.allKeys.isEmpty else { throw Problem.file }
            }
            value = try Value(from: decoder)
        }
    }

    static func read(_ url: URL, limit: Int) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard url.isFileURL else { throw Problem.file }
        let fd = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw Problem.file }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              info.st_size > 0 else { throw Problem.file }
        guard info.st_size <= off_t(limit) else { throw Problem.oversized }
        let size = Int(info.st_size)
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        var data = Data()
        while let chunk = try file.read(upToCount: min(65536, limit + 1 - data.count)), !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= limit else { throw Problem.oversized }
        }
        guard data.count == size else { throw Problem.file }
        return data
    }

    static func template(_ plan: Plan) throws -> Data {
        try plan.validate()
        let data = try JSONEncoder().encode(TemplateFile(format: "tinysteps.plan.1", plan: plan.copy()))
        guard data.count <= planLimit else { throw Problem.oversized }
        return data
    }

    static func importPlan(_ bytes: Data) throws -> Plan {
        guard bytes.count <= planLimit else { throw Problem.oversized }
        guard let file = try? JSONDecoder().decode(Document<TemplateFile>.self, from: bytes).value,
              file.format == "tinysteps.plan.1" else { throw Problem.file }
        try file.plan.validate()
        return file.plan.copy()
    }

    static func code(_ plan: Plan) throws -> String {
        "tinysteps:1:" + (try template(plan)).base64EncodedString()
    }

    static func fromCode(_ text: String) throws -> Plan {
        let prefix = "tinysteps:1:"
        guard text.utf8.count <= planLimit * 4 / 3 + 32 else { throw Problem.oversized }
        let input = text.trimmed
        guard input.hasPrefix(prefix),
              let bytes = Data(base64Encoded: String(input.dropFirst(prefix.count))) else { throw Problem.file }
        return try importPlan(bytes)
    }

    static func backup(_ state: StepsData) throws -> Data {
        try state.validate()
        let data = try JSONEncoder().encode(state)
        guard data.count <= backupLimit else { throw Problem.oversized }
        return data
    }

    static func decode(_ bytes: Data) throws -> StepsData {
        guard bytes.count <= backupLimit else { throw Problem.oversized }
        do {
            let data = try JSONDecoder().decode(Document<StepsData>.self, from: bytes).value
            try data.validate()
            return data
        } catch { throw Problem.file }
    }

    static func csv(_ state: StepsData) -> Data {
        func quote(_ text: String) -> String {
            let safe = "=+-@".contains(text.trimmed.first ?? " ") ? "'" + text : text
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var rows = [[tr("日期"), tr("事情"), tr("类别"), tr("步骤"), tr("预计分钟"), tr("完成时间"), tr("整件完成")]]
        let iso = ISO8601DateFormatter()
        for run in state.runs.reversed() {
            for mark in run.done {
                rows.append([mark.day, run.title, run.category.title, mark.step.title,
                             String(mark.step.minutes), iso.string(from: mark.date),
                             run.finished && run.done.last == mark ? "1" : "0"])
            }
        }
        return Data(("\u{FEFF}" + rows.map { $0.map(quote).joined(separator: ",") }.joined(separator: "\r\n")).utf8)
    }
}

struct Vault {
    let root: URL?
    static let shared = Vault(root: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Access.group))
    private let manager = FileManager.default
    private let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]

    init(root: URL?) { self.root = root }

    private func locked<T>(_ operation: (URL, URL) throws -> T) throws -> T {
        guard let root else { throw Problem.storage }
        let folder = root.appendingPathComponent("Backups", isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true,
                                    attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        let fd = open(root.appendingPathComponent("steps.lock").path, O_CREAT | O_RDWR, mode_t(S_IRUSR | S_IWUSR))
        guard fd >= 0 else { throw Problem.storage }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw Problem.storage }
        defer { flock(fd, LOCK_UN) }
        return try operation(root.appendingPathComponent("steps.json"), folder)
    }

    private func load(_ url: URL) throws -> StepsData {
        if !manager.fileExists(atPath: url.path) {
            let names = try manager.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
            if !names.contains(url.lastPathComponent) { return StepsData() }
        }
        do { return try Transfer.decode(Transfer.read(url, limit: Transfer.backupLimit)) }
        catch { throw Problem.corrupt }
    }

    func read() throws -> StepsData { try locked { file, _ in try load(file) } }

    @discardableResult
    func update(_ change: (inout StepsData) throws -> Void) throws -> StepsData {
        try locked { file, folder in
            var state = try load(file)
            try finishPending(file, current: state)
            try change(&state)
            state.version = UUID()
            let bytes = try Transfer.backup(state)
            try bytes.write(to: file, options: options)
            try? snapshot(bytes, folder, Date())
            return state
        }
    }

    private func list(_ folder: URL) throws -> [URL] {
        try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && Day.parse($0.deletingPathExtension().lastPathComponent) != nil }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func snapshot(_ bytes: Data, _ folder: URL, _ day: Date) throws {
        let target = folder.appendingPathComponent(Day.key(day) + ".json")
        if !manager.fileExists(atPath: target.path) { try bytes.write(to: target, options: options) }
        for url in try list(folder).dropFirst(7) { try manager.removeItem(at: url) }
    }

    func snapshot(at date: Date = Date()) throws {
        try locked { file, folder in
            guard manager.fileExists(atPath: file.path) else { return }
            let state = try load(file)
            try snapshot(Transfer.backup(state), folder, date)
        }
    }

    func backups() throws -> [URL] { try locked { _, folder in try list(folder) } }
    private func safetyURL(_ file: URL) -> URL {
        file.deletingLastPathComponent().appendingPathComponent("before-restore.json")
    }
    private func publish(_ staged: URL, for file: URL) throws {
        guard rename(staged.path, safetyURL(file).path) == 0 else { throw Problem.storage }
    }
    private func finishPending(_ file: URL, current: StepsData? = nil) throws {
        let staged = safetyURL(file).appendingPathExtension("pending")
        guard manager.fileExists(atPath: staged.path), manager.fileExists(atPath: file.path),
              let installed = current ?? (try? load(file)) else { return }
        let previous = try Transfer.decode(Transfer.read(staged, limit: Transfer.backupLimit))
        if previous.version == installed.version {
            try manager.removeItem(at: staged)
        } else {
            try publish(staged, for: file)
        }
    }
    func safetyCopy() throws -> URL? {
        try locked { file, _ in
            try finishPending(file)
            let url = safetyURL(file)
            return manager.fileExists(atPath: url.path) ? url : nil
        }
    }
    func saved(_ url: URL) throws -> StepsData {
        try locked { file, folder in
            if url == safetyURL(file) { try finishPending(file) }
            else if try !list(folder).contains(url) { throw Problem.file }
            return try Transfer.decode(Transfer.read(url, limit: Transfer.backupLimit))
        }
    }

    enum RestorePhase { case staged, installed }

    func restore(_ incoming: StepsData, replacing expected: UUID?,
                 checkpoint: (RestorePhase) throws -> Void = { _ in }) throws -> StepsData {
        try locked { file, _ in
            var state = incoming
            state.version = UUID()
            for i in state.runs.indices { state.runs[i].revision = UUID() }
            let bytes = try Transfer.backup(state)
            let staged = safetyURL(file).appendingPathExtension("pending")
            if manager.fileExists(atPath: file.path) {
                let current = try? load(file)
                guard current?.version == expected else { throw Problem.recovery }
                if let current {
                    try finishPending(file, current: current)
                    try Transfer.backup(current).write(to: staged, options: options)
                    try checkpoint(.staged)
                } else {
                    let quarantine = file.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".damaged")
                    try manager.copyItem(at: file, to: quarantine)
                }
            }
            try bytes.write(to: file, options: options)
            try checkpoint(.installed)
            guard try load(file) == state else { throw Problem.storage }
            try finishPending(file, current: state)
            return state
        }
    }
}
