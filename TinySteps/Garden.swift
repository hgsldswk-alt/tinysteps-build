import SwiftUI

extension Scenery {
    static var names: [String] {
        [tr("青苔"), tr("嫩芽"), tr("小雏菊"), tr("四叶草"), tr("细竹"), tr("蘑菇"),
         tr("水钵"), tr("小松"), tr("石灯笼"), tr("锦鲤"), tr("午睡猫"), tr("红枫"),
         tr("木桥"), tr("睡莲"), tr("白兔"), tr("樱树"), tr("小麻雀"), tr("风铃"),
         tr("青蛙"), tr("竹篱门"), tr("白鹭"), tr("绣球花"), tr("小乌龟"), tr("五重塔")]
    }
}

struct MonthBar: View {
    @EnvironmentObject private var store: StepsStore
    var body: some View {
        HStack {
            Button { store.month = Day.shift(store.month, by: -1) } label: {
                RoundIcon("chevron.left", tr("上个月"))
            }
            Spacer()
            Button { store.month = Day.first(store.now) } label: {
                Text(Day.label(store.month)).font(.title3.bold()).foregroundStyle(Palette.ink)
                    .minimumScaleFactor(0.85).frame(minHeight: 44)
            }.accessibilityHint(tr("回到本月"))
            Spacer()
            Button { store.month = Day.shift(store.month, by: 1) } label: {
                RoundIcon("chevron.right", tr("下个月"))
            }.disabled(Day.month(store.month) >= store.data.latestMonth(asOf: store.now))
        }
    }
}

extension StepsStore {
    func moveOrnament(_ original: Placement, in displayedMonth: String, x: Double, y: Double) {
        guard Day.month(month) == displayedMonth else { return }
        commit { data in
            guard let i = data.gardens[displayedMonth]?.firstIndex(of: original) else { throw Problem.stale }
            data.gardens[displayedMonth]?[i] = Placement(id: original.id, x: x, y: y)
        }
    }
}

struct GardenView: View {
    @EnvironmentObject private var store: StepsStore
    @State private var note: String?
    private var key: String { Day.month(store.month) }
    var body: some View {
        let report = MonthReport(store.data, store.month)
        let g = report.garden
        let displayedMonth = key
        let total = store.data.totalSteps
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageTitle(title: tr("我的石庭")) {
                    Button { store.path.append(.garden(store.month)) } label: {
                        RoundIcon("square.and.arrow.up", tr("导出石庭图"))
                    }.accessibilityIdentifier("garden.share")
                }
                MonthBar()
                GardenScene(pebbles: g.pebbles, piles: g.piles, items: g.items) { kind, x, y in
                    guard let original = g.items.first(where: { $0.id == kind }) else { return }
                    store.moveOrnament(original, in: displayedMonth, x: x, y: y)
                }
                .id(displayedMonth)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .shadow(color: Palette.soil.opacity(0.28), radius: 10, x: 2, y: 7)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(fmt("%d 颗散石 · %d 座石堆", g.pebbles, g.piles))
                HStack(spacing: 10) {
                    PebbleView().frame(width: 34, height: 32)
                    Text(fmt("敲掉 %d 步", report.count))
                    Spacer(minLength: 0)
                    Text(fmt("%d 座石堆", g.piles)).foregroundStyle(store.accent)
                }
                .font(.headline).multilineTextAlignment(.leading)
                .padding(.horizontal, 6).paperCard(10)
                if report.count == 0 {
                    Text(tr("敲掉一步，这里就会多一颗石子。")).font(.callout).foregroundStyle(Palette.soft)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(tr("庭中小景")).font(.title2.bold())
                        Spacer()
                        Text(fmt("累计 %d 步", total)).font(.footnote.bold()).foregroundStyle(Palette.soft)
                    }
                    Text(note ?? tr("点一下摆放或收起，拖动就能换位置。"))
                        .font(.subheadline).foregroundStyle(note == nil ? Palette.soft : Palette.ink)
                }.padding(.top, 6)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 12) {
                    ForEach(Scenery.kinds.indices, id: \.self) { index in
                        ornament(index, total: total, garden: g)
                    }
                }
            }.pageWidth(660)
        }.foregroundStyle(Palette.ink)
        .onChange(of: key) { _, _ in note = nil }
    }

    private func ornament(_ index: Int, total: Int, garden: GardenData) -> some View {
        let displayedMonth = key
        let id = Scenery.kinds[index]
        let placed = garden.items.contains { $0.id == id }
        let requirement = StepsData.requirement(index)
        let earned = total >= requirement
        let restricted = !store.pro && index >= 6
        return Button {
            guard displayedMonth == key else { return }
            note = nil
            if placed {
                store.commit { data in data.gardens[displayedMonth]?.removeAll { $0.id == id } }
            } else if !earned {
                note = fmt("再敲 %d 步就能解锁", requirement - total)
            } else if restricted { store.showPlus() }
            else {
                store.commit { data in
                    guard data.totalSteps >= requirement else { throw Problem.stale }
                    let existing = data.gardens[displayedMonth] ?? []
                    guard !existing.contains(where: { $0.id == id }) else { return }
                    let slot = freeSpot(existing)
                    data.gardens[displayedMonth, default: []].append(Placement(id: id, x: slot.0, y: slot.1))
                }
            }
        } label: {
            VStack(spacing: 3) {
                SceneryView(kind: id).frame(height: 55)
                    .shadow(color: Palette.soil.opacity(0.21), radius: 3, x: 2, y: 4)
                    .opacity(earned || placed ? 1 : 0.45)
                Text(Scenery.names[index]).font(.caption.bold()).lineLimit(2)
                    .minimumScaleFactor(0.75).foregroundStyle(Palette.ink)
                Group {
                    if placed { Image(systemName: "checkmark.circle.fill").accessibilityLabel(tr("已摆放")) }
                    else if !earned { Text(fmt("%d 步", requirement)) }
                    else if restricted { Label(tr("高级版"), systemImage: "lock.fill") }
                    else { Image(systemName: "plus.circle") }
                }.font(.caption2.bold()).foregroundStyle(store.accent).frame(minHeight: 16)
            }
            .frame(maxWidth: .infinity, minHeight: 104).paperCard(7)
            .overlay {
                if placed {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(store.accent, lineWidth: 1.8)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func freeSpot(_ items: [Placement]) -> (Double, Double) {
        let slots = [(0.16,0.2), (0.82,0.77), (0.81,0.17), (0.22,0.77), (0.5,0.16), (0.5,0.82), (0.15,0.5), (0.85,0.48)]
        for (x,y) in slots where items.allSatisfy({ abs($0.x - x) + abs($0.y - y) > 0.21 }) { return (x,y) }
        var best = (0.5, 0.5)
        var clearance = 0.0
        for row in 0...12 {
            let y = 0.14 + Double(row) * 0.06
            for column in 0...16 {
                let x = 0.10 + Double(column) * 0.05
                let gap = items.map { hypot(($0.x - x) * 4 / 3, $0.y - y) }.min() ?? 0
                if gap > clearance {
                    best = (x, y)
                    clearance = gap
                }
            }
        }
        return best
    }
}

struct ReviewView: View {
    @EnvironmentObject private var store: StepsStore
    var body: some View {
        let report = MonthReport(store.data, store.month)
        return ScrollView {
            VStack(spacing: 16) {
                PageTitle(title: tr("月回顾")) {
                    Button {
                        if store.pro { store.path.append(.report(store.month)) } else { store.showPlus() }
                    } label: { RoundIcon("square.and.arrow.up", tr("分享月回顾")) }
                        .accessibilityIdentifier("stats.share")
                }
                MonthBar()
                ReportNumbers(report: report, accent: store.accent)
                CalendarGrid(report: report, accent: store.accent).paperCard(14)
                if !report.finished.isEmpty {
                    Text(tr("搬走的石头")).font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(report.finished) { run in
                        HStack(spacing: 10) {
                            Button { store.path.append(.done(run.id)) } label: {
                                HStack {
                                    CategoryIcon(category: run.category)
                                    VStack(alignment: .leading) {
                                        Text(run.title).font(.headline)
                                        Text(run.done.last?.day ?? "").font(.caption).foregroundStyle(Palette.soft)
                                    }
                                    Spacer()
                                }.contentShape(Rectangle())
                            }
                            Button { store.start(run.plan, routine: run.routineID) } label: {
                                Label(tr("再来一遍"), systemImage: "repeat").compactAction()
                            }
                        }.paperCard(12)
                    }
                }
            }.pageWidth(650)
        }.foregroundStyle(Palette.ink)
    }
}

struct CalendarGrid: View {
    let report: MonthReport
    let accent: Color
    var body: some View {
        let calendar = Day.calendar()
        let start = Day.first(report.date)
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let n = calendar.range(of: .day, in: .month, for: start)?.count ?? 31
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let month = Day.month(start)
        return VStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(0..<7, id: \.self) { i in
                    Text(symbols[(calendar.firstWeekday - 1 + i) % 7])
                        .font(.caption.bold()).foregroundStyle(Palette.soft)
                        .lineLimit(1).minimumScaleFactor(0.65).frame(minWidth: 0, maxWidth: .infinity)
                }
            }
            Divider()
            ForEach(0..<((offset + n + 6) / 7), id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = row * 7 + column - offset + 1
                        if (1...n).contains(day) {
                            let count = report.days[month + String(format: "-%02d", day)] ?? 0
                            cell(day, count)
                        } else {
                            Color.clear.frame(minWidth: 0, maxWidth: .infinity, minHeight: 41).accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }

    private func cell(_ day: Int, _ count: Int) -> some View {
        VStack(spacing: 2) {
            Text(String(day)).font(.caption.weight(.medium))
            ViewThatFits(in: .horizontal) {
                if count > 0 {
                    HStack(spacing: 2) {
                        PebbleView().frame(width: 13, height: 13)
                        Text(String(count)).font(.caption.bold()).foregroundStyle(accent)
                    }.fixedSize()
                }
                Text(count > 0 ? String(count) : "·")
                    .font(.caption.bold()).foregroundStyle(count > 0 ? accent : Palette.soft)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6).monospacedDigit()
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 41)
        .background(accent.opacity(count == 0 ? 0 : min(0.16, 0.06 + Double(count) * 0.013)),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fmt("%d 日，%d 步", day, count))
    }
}

struct ReportNumbers: View {
    let report: MonthReport
    let accent: Color
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let garden = report.garden
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 14))
        VStack(spacing: 12) {
            layout {
                GardenScene(pebbles: garden.pebbles, piles: garden.piles, items: garden.items)
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
                    .frame(maxWidth: 210)
                    .shadow(color: Palette.soil.opacity(0.22), radius: 5, x: 1, y: 4)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    stat(tr("敲掉的步数"), String(report.count))
                    stat(tr("做完的事"), String(report.finished.count))
                }
            }
            Divider()
            layout {
                stat(tr("最常做的类别"), report.favorite?.title ?? "—")
                stat(tr("最长连续"), report.longest == 1 ? tr("1 天") : fmt("%d 天", report.longest))
            }
        }.multilineTextAlignment(.leading).paperCard(14)
    }
    private func stat(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).foregroundStyle(accent).font(.caption.bold())
            Text(value).font(.title3.bold()).minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
