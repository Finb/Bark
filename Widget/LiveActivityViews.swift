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

    /// progress 锁屏卡按内容自适应高度（设计师规格：无 subtitle 约 56pt，带 subtitle 约 72pt，均 <= 80pt）
    private var isAdaptiveProgress: Bool {
        !isStale && style == .progress
    }

    var body: some View {
        Group {
            if isStale {
                staleContent
            } else if style == .text {
                textLayout
            } else if style == .progress {
                progressLayout
            } else {
                standardLayout
            }
        }
        .padding(.horizontal, isAdaptiveProgress ? 12 : 14)
        .padding(.vertical, isAdaptiveProgress ? 12 : 10)
        .frame(height: isAdaptiveProgress ? nil : 112)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isStale ? 0.6 : 1)
    }

    private var progressLayout: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                CircularProgressView(
                    progress: state.clampedProgress,
                    size: 40,
                    lineWidthOverride: 4,
                    usesGradient: true,
                    trackColor: Color.white.opacity(0.20)
                )
                if let emoji = state.emoji, !emoji.isEmpty {
                    Text(emoji)
                        .font(.system(size: 18))
                        .fixedSize()
                }
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(state.title ?? "")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let subtitle = state.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 8)

            Text(state.progressText)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        case .timer:
            TimerTextView(state: state)
        case .countdown:
            CountdownTextView(state: state)
        case .progress, .text:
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
    var height: CGFloat = 6
    var usesGradient: Bool = false

    private var fillStyle: AnyShapeStyle {
        if usesGradient {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [LiveActivityTheme.accent, LiveActivityTheme.accent.opacity(0.75)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        return AnyShapeStyle(LiveActivityTheme.accent)
    }

    var body: some View {
        let clamped = progress.isFinite ? min(1, max(0, progress)) : 0
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.22))
                Capsule()
                    .fill(fillStyle)
                    .frame(width: clamped * geometry.size.width)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
    }
}

struct CircularProgressView: View {
    let progress: Double
    var size: CGFloat = 18
    var lineWidthOverride: CGFloat? = nil
    var usesGradient: Bool = false
    var trackColor: Color = Color.secondary.opacity(0.3)

    private var clamped: Double {
        progress.isFinite ? min(1, max(0, progress)) : 0
    }

    private var strokeWidth: CGFloat {
        lineWidthOverride ?? max(2, size * 0.14)
    }

    private var fillStyle: AnyShapeStyle {
        if usesGradient {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color(red: 0x2A / 255.0, green: 0x78 / 255.0, blue: 0xF2 / 255.0),
                        Color(red: 0x5B / 255.0, green: 0x9D / 255.0, blue: 0xFF / 255.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        return AnyShapeStyle(LiveActivityTheme.accent)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, lineWidth: strokeWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    fillStyle,
                    style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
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
