import AppIntents
import SwiftUI
import WidgetKit

extension StepEntry: TimelineEntry {}

private struct StepProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepEntry {
        let now = Date()
        let steps = [
            Step(title: tr("把杯子拿到水槽边"), minutes: 1),
            Step(title: tr("把散纸叠在一起"), minutes: 2),
            Step(title: tr("把笔放进笔筒"), minutes: 1)
        ]
        var data = StepsData()
        let current = Journey(title: tr("收拾书桌"), category: .house, steps: steps, started: now)
        data.runs = [current]
        for n in 0..<5 {
            var run = Journey(title: current.title, category: .house, steps: [], started: now)
            run.done = [Mark(step: steps[0], date: now, day: Day.key(now))]
            if n < 2 { run.steps = Array(steps.dropFirst()) }
            data.runs.append(run)
        }
        data.gardens[Day.month(now)] = [
            Placement(id: "moss", x: 0.67, y: 0.78),
            Placement(id: "pine", x: 0.79, y: 0.36),
            Placement(id: "lantern", x: 0.2, y: 0.52)
        ]
        return StepEntry(data: data, date: now, preview: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (StepEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            completion(StepEntry(data: try? Vault.shared.read(), date: Date()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepEntry>) -> Void) {
        let now = Date()
        let data = try? Vault.shared.read()
        var entries = [StepEntry(data: data, date: now)]
        if let midnight = Day.calendar().dateInterval(of: .day, for: now)?.end {
            entries.append(StepEntry(data: data, date: midnight))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }
}

enum WidgetInk {
    static let sand = Color(red: 1, green: 0.972, blue: 0.93)
    static let charcoal = Color(red: 0.24, green: 0.165, blue: 0.11)
    static let night = Color(red: 0.16, green: 0.125, blue: 0.10)
    static let apricot = Color(red: 1, green: 0.72, blue: 0.51)
    static let cedar = Color(red: 0.49, green: 0.275, blue: 0.14)
    static let sprout = Color(red: 0.82, green: 0.87, blue: 0.67)
}

struct WidgetStone: View {
    let remaining: Int
    let side: CGFloat

    var body: some View {
        ArtImage(remaining == 1 ? "StoneHappy" : (remaining == 2 ? "StoneCalm" : "StoneWorried"))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

struct WidgetKnockStyle: ButtonStyle {
    @Environment(\.widgetRenderingMode) private var mode
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(mode == .fullColor ? Color.white : Color.primary)
            .frame(minHeight: 38)
            .background {
                if mode == .fullColor {
                    ArtCache.image("KnockFabric")
                        .renderingMode(.original)
                        .resizable(capInsets: EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12))
                        .brightness(-0.16)
                        .shadow(color: WidgetInk.charcoal.opacity(0.23), radius: 2, y: 2)
                        .accessibilityHidden(true)
                } else {
                    RoundedRectangle(cornerRadius: 11).strokeBorder(.primary, lineWidth: 1.5)
                }
            }
            .opacity(configuration.isPressed ? 0.78 : 1)
            .frame(minHeight: 44).contentShape(Rectangle())
    }
}

private struct StepWidgetView: View {
    let entry: StepEntry
    var garden = false
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var ink: Color { scheme == .dark ? WidgetInk.sand : WidgetInk.charcoal }
    private var accent: Color { scheme == .dark ? WidgetInk.apricot : WidgetInk.cedar }
    private var surface: Color { scheme == .dark ? WidgetInk.night : WidgetInk.sand }
    private var locked: Bool { family == .systemMedium && !entry.pro }
    private var target: URL? {
        if entry.unavailable { return URL(string: "tinysteps://now") }
        if locked { return URL(string: "tinysteps://plus") }
        if garden { return URL(string: "tinysteps://garden") }
        if let id = entry.journeyID { return URL(string: "tinysteps://now/" + id.uuidString) }
        return URL(string: "tinysteps://now")
    }

    var body: some View {
        Group {
            if entry.unavailable {
                Label(tr("打开一小步"), systemImage: "arrow.up.right.circle")
                    .font(.caption.bold()).multilineTextAlignment(.center).minimumScaleFactor(0.65)
            } else if locked {
                HStack(spacing: 14) {
                    ArtImage("StoneSleep").frame(width: 56, height: 54)
                    Label(tr("高级版"), systemImage: "lock.fill")
                        .font(.headline).foregroundStyle(ink)
                }
            } else if garden {
                gardenView
            } else if family == .accessoryCircular {
                counter
            } else if let id = entry.journeyID, let step = entry.step {
                if family == .accessoryRectangular {
                    lockBar(id, step)
                } else {
                    home(id, step)
                }
            } else {
                empty
            }
        }
        .widgetURL(target)
        .containerBackground(for: .widget) {
            if family == .systemSmall || family == .systemMedium {
                surface.overlay {
                    LinearGradient(colors: [.white.opacity(0.09), WidgetInk.cedar.opacity(0.055)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            } else { Color.clear }
        }
    }

    private var counter: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                PebbleView().frame(width: 18, height: 16).widgetAccentable()
                Text(verbatim: "\(entry.today)").font(.system(.title3, design: .rounded, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.48)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fmt("今天敲了 %d 步", entry.today))
        .privacySensitive()
    }

    private var gardenView: some View {
        let month = Day.label(entry.date)
        return GeometryReader { proxy in
            let tray = min(proxy.size.width * 0.66, proxy.size.height * 4 / 3)
            HStack(spacing: 8) {
                VStack(spacing: 6) {
                    PebbleView().frame(width: 48, height: 44)
                    Text(month).font(.subheadline.bold()).foregroundStyle(ink)
                        .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                GardenScene(pebbles: entry.garden.pebbles, piles: entry.garden.piles, items: entry.garden.items)
                    .frame(width: tray, height: tray * 3 / 4)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .padding(9)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("石庭") + " · " + month)
    }

    private var empty: some View {
        let title = entry.today == 0 ? tr("挑一件做不动的事") : fmt("今天敲了 %d 步", entry.today)
        return VStack(spacing: 4) {
            if family == .accessoryRectangular {
                HStack(spacing: 6) {
                    PebbleView().frame(width: 23, height: 23)
                    Text(title)
                }
            } else {
                BoulderView(progress: entry.today == 0 ? 0 : 1, sleeping: entry.today == 0)
                    .frame(maxWidth: 176, maxHeight: 96)
                Text(title).foregroundStyle(ink).multilineTextAlignment(.center)
            }
        }
        .font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.7)
        .padding(family == .accessoryRectangular ? 0 : 10)
    }

    private func lockBar(_ id: UUID, _ step: StepLiveAttributes.ContentState) -> some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    WidgetStone(remaining: step.remaining, side: 15)
                    Text(step.title).font(.caption2).lineLimit(1).widgetAccentable()
                }
                Text(step.step).font(.subheadline.bold()).lineLimit(2)
            }
            .minimumScaleFactor(0.72).privacySensitive()
            Spacer(minLength: 0)
            Button(intent: KnockStepIntent(id: id, revision: step.revision)) {
                Image(systemName: "checkmark.circle.fill").font(.title2)
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("敲掉它"))
        }
    }

    private func home(_ id: UUID, _ step: StepLiveAttributes.ContentState) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    WidgetStone(remaining: step.remaining, side: 28)
                    Text(tr("现在这一步")).font(.caption.bold()).foregroundStyle(accent)
                        .lineLimit(1).minimumScaleFactor(0.65).widgetAccentable()
                }
                Text(step.step).font(.system(.headline, design: .rounded, weight: .bold))
                    .lineLimit(2).minimumScaleFactor(0.68).privacySensitive()
                    .multilineTextAlignment(.center).frame(maxHeight: .infinity)
                Label(fmt("约 %d 分钟", step.minutes), systemImage: "clock").font(.caption2.weight(.medium))
                    .foregroundStyle(ink.opacity(0.77)).lineLimit(1).minimumScaleFactor(0.75)
                Button(intent: KnockStepIntent(id: id, revision: step.revision, medium: family == .systemMedium)) {
                    Label(tr("敲掉它"), systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(WidgetKnockStyle())
            }
            .frame(maxWidth: .infinity)
            if family == .systemMedium {
                Divider().padding(.vertical, 8)
                comingUp(step)
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func comingUp(_ step: StepLiveAttributes.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !entry.following.isEmpty {
                HStack(spacing: 5) {
                    PebbleView().frame(width: 23, height: 21)
                    Text(tr("下一步")).font(.caption.bold()).foregroundStyle(accent)
                }
                ForEach(entry.following.indices, id: \.self) { index in
                    HStack(spacing: 6) {
                        ArtImage("Rock\(index + 1)").frame(width: 13, height: 12)
                        Text(entry.following[index]).font(.footnote.weight(.medium))
                            .lineLimit(2).minimumScaleFactor(0.7).privacySensitive()
                    }
                }
            } else {
                BoulderView(progress: 1)
            }
            Text(fmt("还剩 %d 步", step.remaining)).font(.caption2.bold())
                .privacySensitive()
                .foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CurrentStepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CurrentStep", provider: StepProvider()) { StepWidgetView(entry: $0) }
            .configurationDisplayName(Text(tr("现在这一步")))
            .description(Text(tr("轻点对勾，敲掉眼前这一步。")))
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
            .contentMarginsDisabled()
    }
}

private struct StoneGardenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StoneGarden", provider: StepProvider()) { StepWidgetView(entry: $0, garden: true) }
            .configurationDisplayName(Text(tr("石庭")))
            .description(Text(tr("看看这个月攒下的小石子。")))
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

private struct DailyCountWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyCount", provider: StepProvider()) { StepWidgetView(entry: $0) }
            .configurationDisplayName(Text(tr("今日步数")))
            .description(Text(tr("在锁屏上查看今天敲掉的步数。")))
            .supportedFamilies([.accessoryCircular])
    }
}

@main
struct TinyStepsWidget: WidgetBundle {
    init() {
        ArtCache.prepareForExport()
    }

    var body: some Widget {
        CurrentStepWidget()
        StoneGardenWidget()
        DailyCountWidget()
        StepActivityWidget()
    }
}
