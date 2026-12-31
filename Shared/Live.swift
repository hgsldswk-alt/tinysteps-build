import ActivityKit
import Foundation
#if !WIDGET_EXTENSION
import UIKit
#endif

struct StepEntry {
    let date: Date
    let journeyID: UUID?
    let step: StepLiveAttributes.ContentState?
    let following: [String]
    let today: Int
    let garden: GardenData
    let pro: Bool
    let unavailable: Bool

    init(data: StepsData?, date: Date, preview: Bool = false) {
        self.date = date
        let run = data?.current
        journeyID = run?.id
        step = run.flatMap { StepLiveAttributes.snapshot($0) }
        following = run.map { $0.steps.dropFirst().prefix(2).map(\.title) } ?? []
        today = preview ? 7 : (data?.steps(on: Day.key(date)) ?? 0)
        garden = data?.garden(month: Day.month(date)) ?? GardenData(pebbles: 0, piles: 0, items: [])
        pro = preview || data?.pro == true
        unavailable = data == nil
    }
}

struct StepLiveAttributes: ActivityAttributes {
    let journeyID: UUID

    struct ContentState: Codable, Hashable {
        let revision: UUID
        let title: String
        let step: String
        let minutes: Int
        let remaining: Int
    }

    static func snapshot(_ journey: Journey) -> ContentState? {
        guard !journey.retired, let step = journey.steps.first else { return nil }
        return ContentState(revision: journey.revision, title: journey.title, step: step.title,
                            minutes: step.minutes, remaining: journey.steps.count)
    }
}

actor StepSyncLane {
    private var tail: Task<Void, Never>?
    private var generation = UUID()

    func run(_ work: @escaping @Sendable () async -> Void) async {
        let previous = tail
        let ticket = UUID()
        let next = Task {
            await previous?.value
            await work()
        }
        generation = ticket
        tail = next
        await next.value
        if generation == ticket { tail = nil }
    }
}

enum Live {
    private static let lane = StepSyncLane()

    static func sync(_ data: StepsData, start: Bool = false, restored: Bool = false) async {
        #if !WIDGET_EXTENSION
        let requested: Set<UUID>
        if restored { requested = Set(data.active.map(\.id)) }
        else if start, let id = data.current?.id { requested = [id] }
        else { requested = [] }
        await lane.run {
            guard let latest = try? Vault.shared.read() else { return }
            await reconcile(latest, requested: requested)
        }
        #endif
    }

    #if !WIDGET_EXTENSION
    private static let pendingKey = "tinysteps.pendingActivities"

    struct Pending {
        var ids: Set<UUID>

        mutating func next(_ data: StepsData, requested: Set<UUID> = [], seen: Set<UUID>) -> Journey? {
            ids.formUnion(requested)
            ids.formIntersection(data.active.map(\.id))
            ids.subtract(seen)
            guard let current = data.current, ids.contains(current.id) else { return nil }
            return current
        }
    }

    private static func reconcile(_ data: StepsData, requested: Set<UUID>) async {
        let active = data.active
        var seen = Set<UUID>()
        for activity in Activity<StepLiveAttributes>.activities {
            let id = activity.attributes.journeyID
            guard let journey = active.first(where: { $0.id == id }),
                  let state = StepLiveAttributes.snapshot(journey), seen.insert(id).inserted else {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            if activity.content.state != state {
                await activity.update(ActivityContent(state: state, staleDate: nil))
            }
        }

        let defaults = UserDefaults.standard
        let prior = Set((defaults.stringArray(forKey: pendingKey) ?? []).compactMap { UUID(uuidString: $0) })
        var pending = Pending(ids: prior)
        if let journey = pending.next(data, requested: requested, seen: seen), await begin(journey) {
            pending.ids.remove(journey.id)
        }
        if pending.ids != prior {
            defaults.set(pending.ids.map(\.uuidString), forKey: pendingKey)
        }
    }

    @MainActor
    private static func begin(_ journey: Journey) -> Bool {
        guard UIApplication.shared.applicationState == .active,
              ActivityAuthorizationInfo().areActivitiesEnabled,
              let state = StepLiveAttributes.snapshot(journey) else { return false }
        let attributes = StepLiveAttributes(journeyID: journey.id)
        let content = ActivityContent(state: state, staleDate: nil)
        return (try? Activity.request(attributes: attributes, content: content, pushType: nil)) != nil
    }
    #endif
}
