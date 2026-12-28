import ActivityKit
import SwiftUI

enum LiveActivityTypography {
    static let largeTimer = Font.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit()
    static let islandValue = Font.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()
    static let compactValue = Font.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()
}

struct LiveActivityLockScreenView: View {
    let attributes: LiveActivityAttributes
    let state: LiveActivityContentState
    let isStale: Bool

    private var style: LiveActivityStyle {
        attributes.resolvedStyle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isStale {
                staleContent
            } else if style == .text {
                textLayout
            } else {
                standardLayout
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(height: 112)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isStale ? 0.6 : 1)
    }

    private var staleContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            titleView
            Text("内容已过期")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var standardLayout: some View {
        VStack(alignment: .leading, spacing: 5) {
            titleView
            if let subtitle = state.subtitle, !subtitle.isEmpty {
                subtitleView(subtitle)
            }
            Spacer(minLength: 0)
            progressOrTimeVisual
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var progressOrTimeVisual: some View {
        switch style {
        case .progress:
            HStack(spacing: 8) {
                ProgressBarView(progress: state.clampedProgress)
                Text(state.progressText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 32, alignment: .trailing)
            }
        case .timer:
            TimerTextView(state: state)
        case .countdown:
            CountdownTextView(state: state)
        case .text:
            EmptyView()
        }
    }

    private var textLayout: some View {
        HStack(alignment: .center, spacing: 10) {
            EmojiText(emoji: state.emoji ?? "🔔", size: 24)
            VStack(alignment: .leading, spacing: 2) {
                titleView
                if let subtitle = state.subtitle, !subtitle.isEmpty {
                    subtitleView(subtitle)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleView: some View {
        Text(state.title ?? "")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private func subtitleView(_ subtitle: String) -> some View {
        Text(subtitle)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
    }
}

struct LiveActivityExpandedBottomView: View {
    let attributes: LiveActivityAttributes
    let state: LiveActivityContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isStale {
                Text("内容已过期")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                Text(state.title ?? "")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let subtitle = state.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                if attributes.resolvedStyle == .progress {
                    ProgressBarView(progress: state.clampedProgress)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ProgressBarView: View {
    let progress: Double

    var body: some View {
        let clamped = progress.isFinite ? min(1, max(0, progress)) : 0
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.22))
                Capsule()
                    .fill(LiveActivityTheme.accent)
                    .frame(width: clamped * geometry.size.width)
            }
        }
        .frame(height: 6)
        .frame(maxWidth: .infinity)
    }
}

struct CircularProgressView: View {
    let progress: Double
    var size: CGFloat = 18

    private var clamped: Double {
        progress.isFinite ? min(1, max(0, progress)) : 0
    }

    var body: some View {
        let lineWidth = max(2, size * 0.14)
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.3), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    LiveActivityTheme.accent,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

struct TimerTextView: View {
    let state: LiveActivityContentState
    var font: Font = LiveActivityTypography.largeTimer

    var body: some View {
        switch state.timerMode() {
        case .countUp(let start):
            Text(start, style: .timer)
                .font(font)
                .monospacedDigit()
        case .countDown(let end):
            if end <= Date.now {
                Text("00:00")
                    .font(font)
                    .foregroundStyle(.secondary)
            } else {
                Text(timerInterval: Date.now...end, countsDown: true, showsHours: true)
                    .font(font)
                    .monospacedDigit()
            }
        case .interval(let start, let end):
            if end <= start {
                Text("00:00")
                    .font(font)
                    .foregroundStyle(.secondary)
            } else {
                Text(timerInterval: start...end, countsDown: false, showsHours: true)
                    .font(font)
                    .monospacedDigit()
            }
        case .none:
            Text("--:--")
                .font(font)
                .foregroundStyle(.secondary)
        }
    }
}

struct CountdownTextView: View {
    let state: LiveActivityContentState
    var font: Font = LiveActivityTypography.largeTimer

    var body: some View {
        if let end = state.endDate() {
            if state.isCountdownEnded() || end <= Date.now {
                Text("已结束")
                    .font(font)
                    .foregroundStyle(.secondary)
            } else {
                let showsHours = end.timeIntervalSince(Date.now) >= 3600
                Text(timerInterval: Date.now...end, countsDown: true, showsHours: showsHours)
                    .font(font)
                    .monospacedDigit()
                    .foregroundStyle(
                        state.countdownRemainingSeconds() < 300
                            ? LiveActivityTheme.accent
                            : Color.primary
                    )
            }
        } else {
            Text("--:--")
                .font(font)
                .foregroundStyle(.secondary)
        }
    }
}

struct EmojiText: View {
    let emoji: String
    var size: CGFloat = 24

    var body: some View {
        Text(emoji.isEmpty ? "🔔" : emoji)
            .font(.system(size: size))
            .fixedSize()
    }
}
