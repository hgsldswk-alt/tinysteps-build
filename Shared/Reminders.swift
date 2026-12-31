import Foundation
import UserNotifications

enum FocusNotice {
    static let prefix = "tinysteps.focus."

    static func identifier(_ id: UUID, _ revision: UUID) -> String {
        prefix + id.uuidString + "." + revision.uuidString
    }

    static func isCurrent(_ key: String, in data: StepsData) -> Bool {
        data.haptics && data.active.contains { identifier($0.id, $0.revision) == key }
    }
}

enum Reminders {
    struct Notice {
        let id: String
        let date: Date
        let title: String
        let body: String
        let route: String
    }

    private struct Source {
        let key: String
        let minute: Int
        let title: String
        let route: String
        let days: Set<String>
    }

    private static let prefix = "tinysteps.reminder."
    private static let cacheKey = "tinysteps.deliveryIDs"
    private static let scheduledKey = "tinysteps.scheduledDates"
    private static let cacheLock = NSLock()
    static let lane = StepSyncLane()

    static func allowed(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    #if !WIDGET_EXTENSION
    enum Permission: Equatable {
        case pending, retry, denied, enabled
        init(_ status: UNAuthorizationStatus, attempted: Bool) {
            if Reminders.allowed(status) { self = .enabled }
            else if status == .denied { self = .denied }
            else { self = attempted ? .retry : .pending }
        }
    }

    static func request() async -> UNAuthorizationStatus {
        let center = UNUserNotificationCenter.current()
        do {
            if try await center.requestAuthorization(options: [.alert, .sound]) { return .authorized }
        } catch {
        }
        return await center.notificationSettings().authorizationStatus
    }
    #endif

    private static func sources(_ data: StepsData) -> [Source] {
        var allDays = Set<String>()
        var byRoutine: [UUID: Set<String>] = [:]
        for run in data.runs {
            for mark in run.done {
                allDays.insert(mark.day)
                if let id = run.routineID { byRoutine[id, default: []].insert(mark.day) }
            }
        }
        var list = data.routines.compactMap { routine -> Source? in
            guard let time = routine.reminder else { return nil }
            let id = routine.id.uuidString
            return Source(key: id, minute: time, title: routine.plan.title,
                          route: "tinysteps://routine/" + id, days: byRoutine[routine.id] ?? [])
        }
        if let time = data.reminder {
            list.append(Source(key: "daily", minute: time, title: tr("一小步"),
                               route: "tinysteps://now", days: allDays))
        }
        return list.filter { (0..<1440).contains($0.minute) }
    }

    static func fireDate(_ minute: Int, on day: Date, calendar: Calendar) -> Date? {
        if let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day),
           calendar.isDate(date, inSameDayAs: day) { return date }
        let start = calendar.startOfDay(for: day)
        guard let change = calendar.timeZone.nextDaylightSavingTimeTransition(after: start.addingTimeInterval(-1)),
              calendar.isDate(change, inSameDayAs: day) else { return nil }
        func wall(_ date: Date) -> Int {
            calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        }
        let last = change.addingTimeInterval(-60)
        let gapStart = calendar.isDate(last, inSameDayAs: day) ? wall(last) + 1 : 0
        return minute >= gapStart && minute < wall(change) ? change : nil
    }

    static func plan(_ data: StepsData, from now: Date, limit: Int = 64,
                     delivered: Set<String> = [], calendar: Calendar = Calendar(identifier: .gregorian)) -> [Notice] {
        let cap = min(limit, 64)
        guard cap > 0 else { return [] }
        let list = sources(data)
        guard !list.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)
        func earlier(_ a: Notice, _ b: Notice) -> Bool {
            a.date != b.date ? a.date < b.date : a.id < b.id
        }
        var offsets = Array(repeating: 0, count: list.count)
        var result: [Notice] = []
        while result.count < cap {
            var batch: [Notice] = []
            for (i, source) in list.enumerated() {
                while offsets[i] < cap + source.days.count + delivered.count + 2 {
                    let offset = offsets[i]
                    offsets[i] += 1
                    guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { break }
                    let key = Day.key(day, zone: calendar.timeZone)
                    let id = prefix + key + "." + source.key
                    guard !source.days.contains(key), !delivered.contains(id),
                          let date = fireDate(source.minute, on: day, calendar: calendar),
                          date > now else { continue }
                    let body = source.key == "daily" ? tr("今天，从一小步开始吧。") : tr("准备好了，就做第一步吧。")
                    batch.append(Notice(id: id, date: date, title: source.title, body: body, route: source.route))
                    break
                }
            }
            guard !batch.isEmpty else { break }
            batch.sort(by: earlier)
            result.append(contentsOf: batch.prefix(cap - result.count))
        }
        return result.sorted(by: earlier)
    }

    static func elapsedIDs(_ scheduled: [String: Date], pending: [String: Date], at now: Date) -> [String] {
        scheduled.compactMap { id, date in date <= now && pending[id] == nil ? id : nil }
    }

    private static func remember(_ ids: [String]) -> Set<String> {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        let defaults = Access.defaults ?? .standard
        let old = defaults.stringArray(forKey: cacheKey) ?? []
        let seen = Set(old).union(ids.filter { $0.hasPrefix(prefix) })
        let recent = Array(seen.sorted().suffix(192))
        if old != recent { defaults.set(recent, forKey: cacheKey) }
        return seen
    }

    static func noteDelivery(_ id: String) {
        _ = remember([id])
    }

    static func mayPresent(_ request: UNNotificationRequest) -> Bool {
        guard request.identifier.hasPrefix(prefix) else { return true }
        guard let latest = try? Vault.shared.read() else { return false }
        return isCurrent(request, in: latest)
    }

    static func isCurrent(_ request: UNNotificationRequest, in data: StepsData,
                          at now: Date = Date(), calendar: Calendar = Day.calendar()) -> Bool {
        guard request.identifier.hasPrefix(prefix) else { return true }
        let day = Day.key(now, zone: calendar.timeZone)
        guard let source = sources(data).first(where: { prefix + day + "." + $0.key == request.identifier }),
              !source.days.contains(day), request.content.userInfo["route"] as? String == source.route,
              let trigger = request.trigger as? UNCalendarNotificationTrigger,
              let fire = fireDate(source.minute, on: now, calendar: calendar) else { return false }
        let parts = trigger.dateComponents
        return parts.hour == calendar.component(.hour, from: fire) && parts.minute == calendar.component(.minute, from: fire)
    }

    static func sync(_ data: StepsData) async {
        await lane.run { await reconcile(data) }
    }

    static func reconcile(_ data: StepsData, reserving: Int = 0) async {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        let pending = await center.pendingNotificationRequests()
        let shown = await center.deliveredNotifications()
        guard let live = try? Vault.shared.read() else { return }
        let latest = live.version == data.version ? data : live
        let staleTimers = pending.map(\.identifier).filter { id in
            id.hasPrefix(FocusNotice.prefix) && !FocusNotice.isCurrent(id, in: latest)
        }
        if !staleTimers.isEmpty { center.removePendingNotificationRequests(withIdentifiers: staleTimers) }

        let own = pending.filter { $0.identifier.hasPrefix(prefix) }
        let defaults = Access.defaults ?? .standard
        let previous = defaults.dictionary(forKey: scheduledKey) as? [String: Date] ?? [:]
        var scheduled = [String: Date]()
        for request in own {
            let trigger = request.trigger as? UNCalendarNotificationTrigger
            scheduled[request.identifier] = trigger?.nextTriggerDate()
        }
        let now = Date()
        let elapsed = elapsedIDs(previous, pending: scheduled, at: now)
        let seen = remember(shown.map { $0.request.identifier } + elapsed)
        let limit = 64 - (pending.count - own.count - staleTimers.count) - max(0, reserving)
        let wanted = allowed(status) ? plan(latest, from: now, limit: limit, delivered: seen) : []
        let ids = Set(wanted.map(\.id))
        let old = Dictionary(uniqueKeysWithValues: own.map { ($0.identifier, $0) })
        let obsolete = old.keys.filter { !ids.contains($0) }
        if !obsolete.isEmpty { center.removePendingNotificationRequests(withIdentifiers: obsolete) }
        for id in obsolete { scheduled[id] = nil }
        if scheduled != previous { defaults.set(scheduled, forKey: scheduledKey) }

        let outdated = shown.filter { !isCurrent($0.request, in: latest, at: now) }.map { $0.request.identifier }
        if !outdated.isEmpty { center.removeDeliveredNotifications(withIdentifiers: outdated) }

        for notice in wanted {
            if let existing = old[notice.id], existing.content.title == notice.title,
               existing.content.userInfo["route"] as? String == notice.route,
               existing.content.body == notice.body, scheduled[notice.id] == notice.date { continue }
            let calendar = Calendar(identifier: .gregorian)
            var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: notice.date)
            parts.calendar = calendar
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            guard trigger.nextTriggerDate() != nil else { continue }
            let content = UNMutableNotificationContent()
            content.title = notice.title
            content.body = notice.body
            content.sound = .default
            content.userInfo = ["route": notice.route]
            let request = UNNotificationRequest(identifier: notice.id, content: content, trigger: trigger)
            do {
                try await center.add(request)
                scheduled[notice.id] = notice.date
                defaults.set(scheduled, forKey: scheduledKey)
            } catch { continue }
        }
    }
}
