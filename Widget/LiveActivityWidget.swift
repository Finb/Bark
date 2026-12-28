import ActivityKit
import SwiftUI
import WidgetKit

struct BarkLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveActivityAttributes.self) { context in
            LiveActivityLockScreenView(
                attributes: context.attributes,
                state: context.state,
                isStale: context.isStale
            )
            .activityBackgroundTint(Color(uiColor: .systemBackground).opacity(0.92))
            .activitySystemActionForegroundColor(LiveActivityTheme.accent)
            .widgetURL(URL(string: "bark://live"))
        } dynamicIsland: { context in
            let style = context.attributes.resolvedStyle
            let state = context.state
            let isStale = context.isStale

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    expandedLeading(style: style, state: state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    expandedTrailing(style: style, state: state, isStale: isStale)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LiveActivityExpandedBottomView(
                        attributes: context.attributes,
                        state: state,
                        isStale: isStale
                    )
                }
            } compactLeading: {
                compactLeading(style: style, state: state)
            } compactTrailing: {
                compactTrailing(style: style, state: state, isStale: isStale)
            } minimal: {
                minimal(style: style, state: state)
            }
            .keylineTint(LiveActivityTheme.accent)
            .widgetURL(URL(string: "bark://live"))
        }
    }

    @ViewBuilder
    private func compactLeading(style: LiveActivityStyle, state: LiveActivityContentState) -> some View {
        switch style {
        case .progress:
            CircularProgressView(progress: state.clampedProgress, size: 18)
        case .timer, .countdown:
            Image(systemName: style.iconName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LiveActivityTheme.accent)
        case .text:
            EmojiText(emoji: state.emoji ?? "🔔", size: 14)
        }
    }

    @ViewBuilder
    private func compactTrailing(
        style: LiveActivityStyle,
        state: LiveActivityContentState,
        isStale: Bool
    ) -> some View {
        if isStale {
            Text("内容已过期")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        } else {
            switch style {
            case .progress:
                Text(state.progressText)
                    .font(LiveActivityTypography.compactValue)
            case .timer:
                TimerTextView(state: state, font: LiveActivityTypography.compactValue)
            case .countdown:
                CountdownTextView(state: state, font: LiveActivityTypography.compactValue)
            case .text:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private func minimal(style: LiveActivityStyle, state: LiveActivityContentState) -> some View {
        switch style {
        case .progress:
            CircularProgressView(progress: state.clampedProgress, size: 16)
        case .timer, .countdown:
            Image(systemName: style.iconName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LiveActivityTheme.accent)
        case .text:
            EmojiText(emoji: state.emoji ?? "🔔", size: 14)
        }
    }

    @ViewBuilder
    private func expandedLeading(style: LiveActivityStyle, state: LiveActivityContentState) -> some View {
        switch style {
        case .text:
            EmojiText(emoji: state.emoji ?? "🔔", size: 22)
        default:
            Image(systemName: style.iconName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(LiveActivityTheme.accent)
        }
    }

    @ViewBuilder
    private func expandedTrailing(
        style: LiveActivityStyle,
        state: LiveActivityContentState,
        isStale: Bool
    ) -> some View {
        if isStale {
            Text("内容已过期")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        } else {
            switch style {
            case .progress:
                Text(state.progressText)
                    .font(LiveActivityTypography.islandValue)
                    .foregroundStyle(LiveActivityTheme.accent)
            case .timer:
                TimerTextView(state: state, font: LiveActivityTypography.islandValue)
            case .countdown:
                CountdownTextView(state: state, font: LiveActivityTypography.islandValue)
            case .text:
                EmptyView()
            }
        }
    }
}
