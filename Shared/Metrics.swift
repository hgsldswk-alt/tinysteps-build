import Foundation

enum Day {
    static func calendar(_ zone: TimeZone = .current) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = .autoupdatingCurrent
        c.timeZone = zone
        return c
    }
    static func key(_ date: Date = Date(), zone: TimeZone = .current) -> String {
        let parts = calendar(zone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    static func month(_ date: Date = Date()) -> String { String(key(date).prefix(7)) }

    static func parse(_ key: String) -> Date? {
        let n = key.split(separator: "-").compactMap { Int($0) }
        guard n.count == 3, key.utf8.count == 10, (1...9999).contains(n[0]),
              (1...12).contains(n[1]), (1...31).contains(n[2]) else { return nil }
        let utc = TimeZone(secondsFromGMT: 0)!
        let c = calendar(utc)
        let components = DateComponents(year: n[0], month: n[1], day: n[2])
        guard let date = c.date(from: components), self.key(date, zone: utc) == key else { return nil }
        return date
    }

    static func first(_ date: Date) -> Date { calendar().dateInterval(of: .month, for: date)?.start ?? date }
    static func shift(_ date: Date, by months: Int) -> Date {
        calendar().date(byAdding: .month, value: months, to: first(date)) ?? date
    }
    static func label(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = calendar()
        f.setLocalizedDateFormatFromTemplate("yMMMM")
        return f.string(from: date)
    }
}

struct MonthReport {
    let date: Date
    let days: [String: Int]
    let count: Int
    let finished: [Journey]
    let favorite: Category?
    let longest: Int
    let garden: GardenData

    init(_ data: StepsData, _ date: Date) {
        let month = Day.month(date)
        var daily: [String: Int] = [:]
        var cats: [Category: Int] = [:]
        for run in data.runs {
            for mark in run.done where mark.day.hasPrefix(month) {
                daily[mark.day, default: 0] += 1
                cats[run.category, default: 0] += 1
            }
        }
        self.date = date
        days = daily
        count = daily.values.reduce(0, +)
        finished = data.runs.filter { $0.finished && $0.done.last?.day.hasPrefix(month) == true }
        favorite = Category.allCases.filter { cats[$0] != nil }.max { cats[$0, default: 0] < cats[$1, default: 0] }
        longest = Self.streak(daily.keys.sorted())
        garden = data.garden(month: month)
    }

    static func streak(_ sortedDays: [String]) -> Int {
        var previous: Date?
        var best = 0
        var length = 0
        for d in sortedDays {
            guard let day = Day.parse(d) else { continue }
            length = (previous?.addingTimeInterval(86400) == day) ? length + 1 : 1
            best = max(best, length)
            previous = day
        }
        return best
    }
}

extension StepsData {
    func latestMonth(asOf now: Date) -> String {
        var latest = Day.month(now)
        for run in runs {
            for mark in run.done { latest = max(latest, mark.day) }
        }
        return max(String(latest.prefix(7)), gardens.keys.max() ?? "")
    }

    func garden(month: String) -> GardenData {
        var loose = 0
        var piles = 0
        for run in runs {
            if run.finished && run.done.last?.day.hasPrefix(month) == true {
                piles += 1
            } else {
                loose += run.done.filter { $0.day.hasPrefix(month) }.count
            }
        }
        let items = gardens[month] ?? []
        return GardenData(pebbles: loose, piles: piles, items: items)
    }

    static func requirement(_ index: Int) -> Int {
        index < 6 ? index + 1 : 10 + (index - 6) * 5
    }
}
