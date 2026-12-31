import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct StepActivityWidget: Widget {
    private typealias Context = ActivityViewContext<StepLiveAttributes>

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StepLiveAttributes.self) { context in
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    WidgetStone(remaining: context.state.remaining, side: 28)
                    Text(context.state.title).font(.subheadline.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.72).privacySensitive()
                    Spacer(minLength: 2)
                    remaining(context).layoutPriority(1)
                }
                .foregroundStyle(WidgetInk.apricot)
                details(context)
            }
            .padding(.horizontal, 17).padding(.vertical, 9)
            .foregroundStyle(WidgetInk.sand)
            .activityBackgroundTint(WidgetInk.night)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(route(context))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 4) {
                        WidgetStone(remaining: context.state.remaining, side: 24)
                        Text(context.state.title).font(.caption.bold())
                            .lineLimit(1).minimumScaleFactor(0.75).privacySensitive()
                    }
                    .foregroundStyle(WidgetInk.apricot)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    remaining(context).padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    details(context)
                }
            } compactLeading: {
                WidgetStone(remaining: context.state.remaining, side: 23)
            } compactTrailing: {
                HStack(spacing: 3) {
                    PebbleView().frame(width: 16, height: 16)
                    Text(verbatim: "\(context.state.remaining)").monospacedDigit()
                }
                .foregroundStyle(WidgetInk.apricot)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(fmt("还剩 %d 步", context.state.remaining))
            } minimal: {
                ZStack {
                    PebbleView().frame(width: 23, height: 23)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(fmt("还剩 %d 步", context.state.remaining))
            }
            .widgetURL(route(context))
            .keylineTint(WidgetInk.apricot)
        }
    }

    private func route(_ context: Context) -> URL? {
        URL(string: "tinysteps://now/" + context.attributes.journeyID.uuidString)
    }

    private func remaining(_ context: Context) -> some View {
        Text(fmt("还剩 %d 步", context.state.remaining))
            .font(.caption.bold()).foregroundStyle(WidgetInk.sprout)
            .lineLimit(1).minimumScaleFactor(0.72)
    }

    private func details(_ context: Context) -> some View {
        let state = context.state
        let id = context.attributes.journeyID
        return VStack(alignment: .leading, spacing: 4) {
            Text(state.step).font(.system(.title3, design: .rounded, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.72).privacySensitive()
                .frame(maxHeight: 54, alignment: .leading)
            HStack(spacing: 8) {
                Label(fmt("约 %d 分钟", state.minutes), systemImage: "clock")
                    .font(.caption).foregroundStyle(WidgetInk.sand.opacity(0.86)).lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if state.remaining > 1 {
                    Button(intent: SkipStepIntent(id: id, revision: state.revision)) {
                        Text(tr("跳过")).foregroundStyle(.white)
                            .padding(.horizontal, 13).frame(minWidth: 52, minHeight: 38)
                            .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 11))
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button(intent: KnockStepIntent(id: id, revision: state.revision)) {
                    Label(tr("完成"), systemImage: "checkmark")
                        .padding(.horizontal, 15)
                }
                .buttonStyle(WidgetKnockStyle())
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .font(.subheadline.bold())
        }
        .foregroundStyle(WidgetInk.sand)
    }
}
