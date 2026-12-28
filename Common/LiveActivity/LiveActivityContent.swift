import Foundation

enum LiveActivityStyle: String, Codable, Hashable, CaseIterable, Sendable {
    case progress, timer, text, countdown

    init(raw: String?) {
        guard let raw = raw else {
            self = .text
            return
        }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self = LiveActivityStyle(rawValue: normalized) ?? .text
    }

    /// SF Symbol name used by the Live Activity widget views.
    var iconName: String {
        switch self {
        case .progress:
            return "chart.bar.fill"
        case .timer:
            return "timer"
        case .countdown:
            return "hourglass"
        case .text:
            return "bell.fill"
        }
    }
}

struct LiveActivityContentState: Codable, Hashable, Sendable {
    var title: String?
    var subtitle: String?
    var progress: Double?
    var startAt: Int?
    var endAt: Int?
    var emoji: String?

    init(
        title: String? = nil,
        subtitle: String? = nil,
        progress: Double? = nil,
        startAt: Int? = nil,
        endAt: Int? = nil,
        emoji: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.progress = progress
        // bark-server serializes absent timestamps as Go zero values (0).
        self.startAt = Self.normalizedTimestamp(startAt)
        self.endAt = Self.normalizedTimestamp(endAt)
        self.emoji = emoji
    }

    private static func normalizedTimestamp(_ value: Int?) -> Int? {
        guard let value = value, value > 0 else { return nil }
        return value
    }

    private enum CodingKeys: String, CodingKey {
        case title, subtitle, progress, startAt, endAt, emoji
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Tolerant decoding: missing keys or values of an unexpected type become nil.
        let title = try? container.decodeIfPresent(String.self, forKey: .title)
        let subtitle = try? container.decodeIfPresent(String.self, forKey: .subtitle)
        let progress = try? container.decodeIfPresent(Double.self, forKey: .progress)
        let startAt = try? container.decodeIfPresent(Int.self, forKey: .startAt)
        let endAt = try? container.decodeIfPresent(Int.self, forKey: .endAt)
        let emoji = try? container.decodeIfPresent(String.self, forKey: .emoji)
        self.init(
            title: title,
            subtitle: subtitle,
            progress: progress,
            startAt: startAt,
            endAt: endAt,
            emoji: emoji
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(subtitle, forKey: .subtitle)
        try container.encodeIfPresent(progress, forKey: .progress)
        try container.encodeIfPresent(startAt, forKey: .startAt)
        try container.encodeIfPresent(endAt, forKey: .endAt)
        try container.encodeIfPresent(emoji, forKey: .emoji)
    }

    var clampedProgress: Double {
        let raw = progress ?? 0
        guard raw.isFinite else { return 0 }
        return min(1, max(0, raw))
    }

    var progressPercent: Int {
        Int((clampedProgress * 100).rounded())
    }

    var progressText: String {
        "\(progressPercent)%"
    }

    func startDate() -> Date? {
        guard let startAt = startAt else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(startAt))
    }

    func endDate() -> Date? {
        guard let endAt = endAt else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(endAt))
    }

    func countdownRemainingSeconds(now: Date = Date()) -> Int {
        guard let endAt = endAt else { return 0 }
        return max(0, endAt - Int(now.timeIntervalSince1970))
    }

    func isCountdownEnded(now: Date = Date()) -> Bool {
        guard endAt != nil else { return false }
        return countdownRemainingSeconds(now: now) == 0
    }

    static func formatRemaining(_ seconds: Int) -> String {
        let total = max(0, seconds)
        if total >= 3600 {
            return "\(total / 3600)小时\((total % 3600) / 60)分"
        }
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    enum LiveActivityTimerMode: Equatable {
        case countUp(from: Date)
        case countDown(to: Date)
        case interval(from: Date, to: Date)
        case none
    }

    func timerMode() -> LiveActivityTimerMode {
        switch (startDate(), endDate()) {
        case let (start?, end?):
            return .interval(from: start, to: end)
        case let (start?, nil):
            return .countUp(from: start)
        case let (nil, end?):
            return .countDown(to: end)
        case (nil, nil):
            return .none
        }
    }

    func staleDate(from now: Date = Date()) -> Date {
        if let end = endDate() {
            return end.addingTimeInterval(60)
        }
        return now.addingTimeInterval(15 * 60)
    }
}

struct LiveActivityLaunchParameters: Equatable {
    let style: LiveActivityStyle
    let state: LiveActivityContentState

    static func parse(queryItems: [URLQueryItem]) -> LiveActivityLaunchParameters? {
        var rawStyle: String?
        var title: String?
        var subtitle: String?
        var progress: Double?
        var startAt: Int?
        var endAt: Int?
        var emoji: String?

        for item in queryItems {
            switch item.name {
            case "style":
                rawStyle = item.value
            case "title":
                title = item.value
            case "subtitle":
                subtitle = item.value
            case "emoji":
                emoji = item.value
            case "progress":
                if let value = item.value, let number = Double(value), number.isFinite {
                    progress = number
                }
            case "startAt":
                if let value = item.value, let number = Int(value) {
                    startAt = number
                }
            case "endAt":
                if let value = item.value, let number = Int(value) {
                    endAt = number
                }
            default:
                break
            }
        }

        guard let rawStyle = rawStyle,
              let style = LiveActivityStyle(
                  rawValue: rawStyle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
              )
        else {
            return nil
        }
        let state = LiveActivityContentState(
            title: title,
            subtitle: subtitle,
            progress: progress,
            startAt: startAt,
            endAt: endAt,
            emoji: emoji
        )
        return LiveActivityLaunchParameters(style: style, state: state)
    }

    static func parse(query: String) -> LiveActivityLaunchParameters? {
        let trimmed = query.trimmingCharacters(in: CharacterSet(charactersIn: "?"))
        let items: [URLQueryItem] = trimmed.split(separator: "&", omittingEmptySubsequences: false).compactMap { part in
            let pair = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let key = pair.first else { return nil }
            let name = String(key).removingPercentEncoding ?? String(key)
            let value = pair.count > 1 ? (String(pair[1]).removingPercentEncoding ?? String(pair[1])) : ""
            return URLQueryItem(name: name, value: value)
        }
        return parse(queryItems: items)
    }
}
