import AppIntents
import Foundation
import WidgetKit

extension Notification.Name {
    static let tinyStepsChanged = Notification.Name("com.hgsldswk.tinysteps.changed")
}

private enum StepAction {
    static func perform(id: String, revision: String, skip: Bool, medium: Bool) async throws {
        guard let journeyID = UUID(uuidString: id), let token = UUID(uuidString: revision) else { return }
        defer { WidgetCenter.shared.reloadAllTimelines() }
        let saved: StepsData
        do {
            saved = try Vault.shared.update { data in
                guard !medium || data.pro else { throw Problem.premium }
                try data.advance(id: journeyID, revision: token, skip: skip)
            }
        } catch Problem.stale {
            saved = try Vault.shared.read()
        }
        await MainActor.run {
            NotificationCenter.default.post(name: .tinyStepsChanged, object: nil)
        }
        await Live.sync(saved)
        await Reminders.sync(saved)
    }
}

struct KnockStepIntent: AppIntent {
    static var title: LocalizedStringResource = "敲掉它"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun = false
    @Parameter(title: "事情编号") var journey: String
    @Parameter(title: "步骤版本") var revision: String
    @Parameter(title: "来自中号小组件", default: false) var medium: Bool

    init() {}
    init(id: UUID, revision: UUID, medium: Bool = false) {
        self.journey = id.uuidString
        self.revision = revision.uuidString
        self.medium = medium
    }

    func perform() async throws -> some IntentResult {
        try await StepAction.perform(id: journey, revision: revision, skip: false, medium: medium)
        return .result()
    }
}

extension KnockStepIntent: LiveActivityIntent {}

struct SkipStepIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "跳过"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun = false
    @Parameter(title: "事情编号") var journey: String
    @Parameter(title: "步骤版本") var revision: String

    init() {}
    init(id: UUID, revision: UUID) {
        self.journey = id.uuidString
        self.revision = revision.uuidString
    }

    func perform() async throws -> some IntentResult {
        try await StepAction.perform(id: journey, revision: revision, skip: true, medium: false)
        return .result()
    }
}
