import Foundation

func tr(_ key: String) -> String { NSLocalizedString(key, comment: "") }
func fmt(_ key: String, _ values: CVarArg...) -> String {
    String(format: tr(key), locale: Locale.current, arguments: values)
}

enum Category: String, CaseIterable, Codable, Identifiable {
    case house, work, outside, errands, body, people, gentle
    var id: String { rawValue }
    var title: String {
        switch self {
        case .house: return tr("家务")
        case .work: return tr("学习与工作")
        case .outside: return tr("出门")
        case .errands: return tr("办手续")
        case .body: return tr("照顾自己")
        case .people: return tr("人际")
        case .gentle: return tr("情绪低落时")
        }
    }
    var icon: String {
        switch self {
        case .house: return "house.fill"
        case .work: return "book.closed.fill"
        case .outside: return "backpack.fill"
        case .errands: return "doc.text.fill"
        case .body: return "sun.max.fill"
        case .people: return "bubble.left.and.bubble.right.fill"
        case .gentle: return "leaf.fill"
        }
    }
}

struct Step: Identifiable, Codable, Equatable, Hashable {
    var id = UUID()
    var title: String
    var minutes: Int
}

struct Plan: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var title: String
    var category: Category
    var steps: [Step]
    var minutes: Int { steps.reduce(0) { $0 + $1.minutes } }
    func copy() -> Plan {
        Plan(id: UUID().uuidString, title: title, category: category,
             steps: steps.map { Step(title: $0.title, minutes: $0.minutes) })
    }
    func validate() throws {
        guard !id.isEmpty, id.utf8.count <= 100, title.validLine,
              (1...60).contains(steps.count), Set(steps.map(\.id)).count == steps.count,
              steps.allSatisfy({ $0.title.validLine && (1...180).contains($0.minutes) })
        else { throw Problem.invalid }
    }
}

struct TemplateOverride: Codable, Equatable {
    private struct Change: Codable, Equatable {
        let id: UUID
        let title: String?
        let minutes: Int?
    }

    let id: String
    private let title: String?
    private let category: Category?
    private let steps: [Change]
    private static let originals = ["zh-Hans", "en", "ja"].flatMap { Catalog.plans(language: $0) }

    init(_ plan: Plan, original: Plan) {
        id = plan.id
        title = plan.title == original.title ? nil : plan.title
        category = plan.category == original.category ? nil : plan.category
        steps = plan.steps.map { step in
            let base = original.steps.first { $0.id == step.id }
            return Change(id: step.id, title: step.title == base?.title ? nil : step.title,
                          minutes: step.minutes == base?.minutes ? nil : step.minutes)
        }
    }

    func applying(to original: Plan) -> Plan {
        if let title, category == original.category, Set(steps.map(\.id)).count == steps.count,
           Self.originals.contains(where: { base in
               base.id == id && base.title == title && base.steps.count == steps.count &&
               zip(base.steps, steps).allSatisfy { step, edit in
                   step.title == edit.title && step.minutes == edit.minutes
               }
           }) { return original }
        let resolved = steps.map { change in
            let base = original.steps.first { $0.id == change.id }
            return Step(id: change.id, title: change.title ?? base?.title ?? "",
                        minutes: change.minutes ?? base?.minutes ?? 0)
        }
        return Plan(id: id, title: title ?? original.title, category: category ?? original.category, steps: resolved)
    }

    func validate() throws {
        guard let original = Catalog.all.first(where: { $0.id == id }) else { throw Problem.invalid }
        try applying(to: original).validate()
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var validLine: Bool {
        !trimmed.isEmpty && utf8.count <= 600 && count <= 140 &&
        rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
    }
}

struct Routine: Identifiable, Codable, Equatable {
    var id = UUID()
    var plan: Plan
    var reminder: Int?
}

struct Mark: Codable, Equatable {
    var step: Step
    var date: Date
    var day: String
}

struct Journey: Identifiable, Codable, Equatable {
    var id = UUID()
    var revision = UUID()
    var routineID: UUID?
    var title: String
    var category: Category
    var steps: [Step]
    var started: Date
    var done: [Mark] = []
    var retired = false
    var finished: Bool { steps.isEmpty && !done.isEmpty && !retired }
    var total: Int { done.count + steps.count }
    var progress: Double { Double(done.count) / Double(max(1, total)) }
    var plan: Plan {
        Plan(id: id.uuidString, title: title, category: category, steps: done.map(\.step) + steps)
    }
    var remaining: Plan { Plan(id: id.uuidString, title: title, category: category, steps: steps) }
    var elapsed: Int {
        guard let end = done.last?.date else { return 0 }
        return max(1, Int(ceil(end.timeIntervalSince(started) / 60)))
    }
}

struct Placement: Identifiable, Codable, Equatable {
    var id: String
    var x: Double
    var y: Double
}

struct GardenData {
    var pebbles: Int
    var piles: Int
    var items: [Placement]
}

enum Limit {
    case journey, routine, template
    var maximum: Int {
        switch self {
        case .journey: return 2
        case .routine: return 3
        case .template: return 5
        }
    }
    func allows(_ count: Int, pro: Bool) -> Bool { pro || count < maximum }
}

enum Problem: LocalizedError {
    case invalid, stale, storage, oversized, premium, corrupt, file, recovery
    var errorDescription: String? {
        switch self {
        case .invalid: return tr("请检查文件或步骤。每行最多 140 字，每件事可有 1–60 步。")
        case .stale: return tr("这一步已经变了，请查看最新进度。")
        case .storage: return tr("无法保存，请检查可用空间后重试。")
        case .oversized: return tr("文件太大。模板限 128 KB，备份限 32 MB。")
        case .premium: return tr("已达到免费版上限。")
        case .corrupt: return tr("无法读取数据。原文件已保留，可从备份恢复。")
        case .file: return tr("文件格式不正确或已损坏，原有内容未改动。")
        case .recovery: return tr("数据有更新，请重新选择备份。")
        }
    }
}

struct StepsData: Codable, Equatable {
    var schema = 1
    var version = UUID()
    var runs: [Journey] = []
    var focusedID: UUID?
    var lastCompletion: UUID?
    var routines: [Routine] = []
    var custom: [Plan] = []
    var overrides: [TemplateOverride] = []
    var hidden: Set<String> = []
    var recent: [String] = []
    var gardens: [String: [Placement]] = [:]
    var reminder: Int?
    var haptics = true
    var theme = 0
    var pro: Bool { Access.pro }
    var active: [Journey] { runs.filter { !$0.finished && !$0.retired } }
    var current: Journey? {
        active.first { $0.id == focusedID } ?? active.first
    }
    var totalSteps: Int { runs.reduce(0) { $0 + $1.done.count } }
    var library: [Plan] {
        custom + Catalog.all.map { original in
            overrides.first { $0.id == original.id }?.applying(to: original) ?? original
        }
    }
    var visible: [Plan] { library.filter { !hidden.contains($0.id) } }
    func steps(on day: String) -> Int {
        runs.reduce(0) { $0 + $1.done.filter { $0.day == day }.count }
    }

    @discardableResult
    mutating func start(_ plan: Plan, routineID: UUID? = nil, at now: Date = Date(), premium: Bool? = nil) throws -> UUID {
        try plan.validate()
        guard Limit.journey.allows(active.count, pro: premium ?? pro) else { throw Problem.premium }
        let linked = routines.first { $0.id == routineID }?.id
        let run = Journey(routineID: linked, title: plan.title, category: plan.category,
                          steps: plan.copy().steps, started: now)
        lastCompletion = nil
        runs.insert(run, at: 0)
        focusedID = run.id
        if library.contains(where: { $0.id == plan.id }) {
            recent = Array(([plan.id] + recent.filter { $0 != plan.id }).prefix(8))
        }
        return run.id
    }

    private func index(_ id: UUID, _ revision: UUID) throws -> Int {
        guard let i = runs.firstIndex(where: { $0.id == id && $0.revision == revision && !$0.retired })
        else { throw Problem.stale }
        return i
    }

    mutating func advance(id: UUID, revision: UUID, skip: Bool, at now: Date = Date(),
                          zone: TimeZone = .current) throws {
        let i = try index(id, revision)
        guard !runs[i].steps.isEmpty, !skip || runs[i].steps.count > 1 else { throw Problem.stale }
        let step = runs[i].steps.removeFirst()
        if skip { runs[i].steps.append(step) }
        else { runs[i].done.append(Mark(step: step, date: now, day: Day.key(now, zone: zone))) }
        runs[i].revision = UUID()
        if !skip { lastCompletion = runs[i].finished ? id : nil }
        if runs[i].finished && focusedID == id { focusedID = active.first?.id }
    }

    mutating func undo(_ run: Journey) throws {
        let i = try index(run.id, run.revision)
        guard !runs[i].finished || lastCompletion == run.id,
              let mark = runs[i].done.popLast() else { throw Problem.stale }
        lastCompletion = nil
        runs[i].steps.insert(mark.step, at: 0)
        runs[i].revision = UUID()
        focusedID = run.id
    }

    mutating func edit(_ run: Journey, remaining plan: Plan) throws {
        let i = try index(run.id, run.revision)
        guard !runs[i].finished else { throw Problem.stale }
        try plan.validate()
        var changed = runs[i]
        changed.steps = plan.steps
        changed.category = plan.category
        changed.title = plan.title
        changed.revision = UUID()
        try changed.plan.validate()
        runs[i] = changed
    }

    mutating func retire(_ run: Journey) throws {
        let i = try index(run.id, run.revision)
        guard !runs[i].finished else { throw Problem.stale }
        if runs[i].done.isEmpty { runs.remove(at: i) }
        else { runs[i].retired = true; runs[i].revision = UUID() }
        if focusedID == run.id { focusedID = active.first?.id }
    }

    mutating func deleteRoutine(_ id: UUID) {
        routines.removeAll { $0.id == id }
        for i in runs.indices where runs[i].routineID == id && !runs[i].finished && !runs[i].retired {
            runs[i].routineID = nil
        }
    }

    mutating func saveRoutine(_ plan: Plan, premium: Bool? = nil) throws {
        try plan.validate()
        guard Limit.routine.allows(routines.count, pro: premium ?? pro) else { throw Problem.premium }
        let saved = Routine(plan: plan.copy())
        routines.insert(saved, at: 0)
        if let i = runs.firstIndex(where: { $0.id.uuidString == plan.id }),
           !routines.contains(where: { $0.id == runs[i].routineID }) {
            runs[i].routineID = saved.id
        }
    }

    mutating func saveTemplate(_ plan: Plan, premium: Bool? = nil) throws {
        try plan.validate()
        if let i = custom.firstIndex(where: { $0.id == plan.id }) {
            custom[i] = plan
        } else if let original = Catalog.all.first(where: { $0.id == plan.id }) {
            overrides.removeAll { $0.id == plan.id }
            if plan != original { overrides.append(TemplateOverride(plan, original: original)) }
        } else {
            guard Limit.template.allows(custom.count, pro: premium ?? pro) else { throw Problem.premium }
            custom.insert(plan, at: 0)
        }
    }
}

enum Access {
    static let group = "group.com.hgsldswk.tinysteps"
    static let defaults = UserDefaults(suiteName: group)
    static var pro: Bool { defaults?.bool(forKey: "verifiedUnlock") == true }
}
