import Foundation

struct StepSplit: Hashable {
    let journeyID: UUID
    let revision: UUID
    let original: Step
    let capacity: Int

    init?(_ run: Journey) {
        guard !run.retired, let first = run.steps.first else { return nil }
        journeyID = run.id
        revision = run.revision
        original = first
        capacity = min(8, 60 - run.total + 1)
    }

    struct Part: Equatable {
        let title: String
        let minutes: Int
    }

    enum Preview: Equatable {
        case tooFew, tooMany, invalidLine, ready([Part])
    }

    func preview(_ text: String) -> Preview {
        var titles = [String]()
        for line in text.split(whereSeparator: \.isNewline) {
            let title = String(line).trimmed
            guard !title.isEmpty else { continue }
            guard titles.count < capacity else { return .tooMany }
            guard title.validLine else { return .invalidLine }
            titles.append(title)
        }
        guard titles.count >= 2 else { return .tooFew }
        let total = max(original.minutes, titles.count)
        let (each, extra) = total.quotientAndRemainder(dividingBy: titles.count)
        return .ready(titles.enumerated().map { index, title in
            Part(title: title, minutes: each + (index >= titles.count - extra ? 1 : 0))
        })
    }

    struct Receipt {
        let journeyID: UUID
        let revision: UUID
        let original: Step
        let inserted: [Step]

        func matches(_ run: Journey) -> Bool {
            !run.retired && run.id == journeyID && run.revision == revision && run.steps.starts(with: inserted)
        }
    }
}

extension StepsData {
    mutating func split(_ target: StepSplit, text: String) throws -> StepSplit.Receipt {
        guard let run = current, StepSplit(run) == target else { throw Problem.stale }
        guard case let .ready(parts) = target.preview(text) else { throw Problem.invalid }
        let replacements = parts.map { Step(title: $0.title, minutes: $0.minutes) }
        var plan = run.remaining
        plan.steps.replaceSubrange(0..<1, with: replacements)
        try edit(run, remaining: plan)
        guard let changed = current else { throw Problem.stale }
        return StepSplit.Receipt(journeyID: run.id, revision: changed.revision,
                                 original: target.original, inserted: replacements)
    }

    mutating func undoSplit(_ receipt: StepSplit.Receipt) throws {
        guard let run = current, receipt.matches(run) else { throw Problem.stale }
        var plan = run.remaining
        plan.steps.replaceSubrange(0..<receipt.inserted.count, with: [receipt.original])
        try edit(run, remaining: plan)
    }
}
