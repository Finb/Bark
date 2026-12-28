import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        print("CHECK FAILED: \(message)")
        exit(1)
    }
}

private func data(_ json: String) -> Data {
    Data(json.utf8)
}

// MARK: - Style fallback

check(LiveActivityStyle(raw: nil) == .text, "nil style falls back to .text")
check(LiveActivityStyle(raw: "") == .text, "empty style falls back to .text")
check(LiveActivityStyle(raw: "unknown") == .text, "unknown style falls back to .text")
check(LiveActivityStyle(raw: "  PROGRESS \n") == .progress, "style is trimmed and lowercased")
check(LiveActivityStyle(raw: "timer") == .timer, "timer style")
check(LiveActivityStyle(raw: "text") == .text, "text style")
check(LiveActivityStyle(raw: "countdown") == .countdown, "countdown style")
check(LiveActivityStyle.allCases.count == 4, "four styles")

// MARK: - Tolerant decoding

let minimal = try JSONDecoder().decode(LiveActivityContentState.self, from: data(#"{"title":"Hi"}"#))
check(minimal.title == "Hi", "minimal title")
check(minimal.subtitle == nil, "missing subtitle is nil")
check(minimal.progress == nil, "missing progress is nil")
check(minimal.startAt == nil, "missing startAt is nil")
check(minimal.endAt == nil, "missing endAt is nil")
check(minimal.emoji == nil, "missing emoji is nil")

let tolerant = try JSONDecoder().decode(
    LiveActivityContentState.self,
    from: data(#"{"title":"Hi","progress":"oops","endAt":"also oops","emoji":null}"#)
)
check(tolerant.title == "Hi", "tolerant keeps valid field")
check(tolerant.progress == nil && tolerant.endAt == nil && tolerant.emoji == nil, "bad/null fields become nil")

let full = try JSONDecoder().decode(
    LiveActivityContentState.self,
    from: data(#"{"title":"Deploy","subtitle":"Backend","progress":0.45,"startAt":1000,"endAt":2000,"emoji":"🚀"}"#)
)
check(full.title == "Deploy", "full title")
check(full.subtitle == "Backend", "full subtitle")
check(full.progress == 0.45, "full progress")
check(full.startAt == 1000 && full.endAt == 2000, "full timestamps")
check(full.emoji == "🚀", "full emoji")

let encoded = try JSONEncoder().encode(full)
let roundTrip = try JSONDecoder().decode(LiveActivityContentState.self, from: encoded)
check(roundTrip == full, "encode/decode round trip")

// bark-server sends Go zero values for absent fields.
let zeroValues = try JSONDecoder().decode(
    LiveActivityContentState.self,
    from: data(#"{"title":"Hi","subtitle":"","progress":0,"startAt":0,"endAt":0,"emoji":""}"#)
)
check(zeroValues.title == "Hi", "zero-value payload title")
check(zeroValues.subtitle == "" && zeroValues.emoji == "", "zero-value payload keeps empty strings")
check(zeroValues.progress == 0, "zero-value payload progress")
check(zeroValues.startAt == nil && zeroValues.endAt == nil, "zero timestamps decode to nil")
check(
    LiveActivityContentState(startAt: 0, endAt: -1).startDate() == nil
        && LiveActivityContentState(startAt: 0, endAt: -1).endDate() == nil,
    "memberwise init normalizes non-positive timestamps to nil"
)

// MARK: - Progress

check(LiveActivityContentState(progress: nil).clampedProgress == 0, "nil progress is 0")
check(LiveActivityContentState(progress: .nan).clampedProgress == 0, "NaN progress is 0")
check(LiveActivityContentState(progress: .infinity).clampedProgress == 0, "infinite progress is 0")
check(LiveActivityContentState(progress: -1).clampedProgress == 0, "negative progress clamps to 0")
check(LiveActivityContentState(progress: 2).clampedProgress == 1, "progress above 1 clamps to 1")
check(LiveActivityContentState(progress: 0.45).clampedProgress == 0.45, "valid progress unchanged")
check(LiveActivityContentState(progress: 0.45).progressPercent == 45, "progressPercent")
check(LiveActivityContentState(progress: 0.45).progressText == "45%", "progressText")
check(LiveActivityContentState(progress: 2).progressText == "100%", "clamped progressText")

// MARK: - Timer mode

let start = Date(timeIntervalSince1970: 1000)
let end = Date(timeIntervalSince1970: 2000)
check(
    LiveActivityContentState(startAt: 1000, endAt: 2000).timerMode() == .interval(from: start, to: end),
    "both timestamps -> interval"
)
check(
    LiveActivityContentState(startAt: 1000).timerMode() == .countUp(from: start),
    "only startAt -> countUp"
)
check(
    LiveActivityContentState(endAt: 2000).timerMode() == .countDown(to: end),
    "only endAt -> countDown"
)
check(LiveActivityContentState().timerMode() == .none, "no timestamps -> none")
check(
    LiveActivityContentState(startAt: 1000, endAt: 0).timerMode() == .countUp(from: start),
    "startAt > 0 with endAt == 0 -> countUp"
)
check(
    LiveActivityContentState(startAt: 0, endAt: 2000).timerMode() == .countDown(to: end),
    "startAt == 0 with endAt > 0 -> countDown"
)
check(LiveActivityContentState(startAt: 1000).startDate() == start, "startDate")
check(LiveActivityContentState(startAt: 1000).endDate() == nil, "endDate nil")
check(LiveActivityContentState(endAt: 2000).endDate() == end, "endDate")

// MARK: - Countdown

let now = Date(timeIntervalSince1970: 1800)
let countdown = LiveActivityContentState(endAt: 2000)
check(countdown.countdownRemainingSeconds(now: now) == 200, "remaining seconds")
check(!countdown.isCountdownEnded(now: now), "not ended before endAt")
check(countdown.countdownRemainingSeconds(now: Date(timeIntervalSince1970: 2100)) == 0, "remaining never negative")
check(countdown.isCountdownEnded(now: Date(timeIntervalSince1970: 2000)), "ended at endAt")
check(countdown.isCountdownEnded(now: Date(timeIntervalSince1970: 2100)), "ended after endAt")
check(!LiveActivityContentState().isCountdownEnded(now: now), "no endAt is not ended")
let zeroEndCountdown = LiveActivityContentState(endAt: 0)
check(!zeroEndCountdown.isCountdownEnded(now: now), "endAt == 0 is not ended")
check(zeroEndCountdown.countdownRemainingSeconds(now: now) == 0, "endAt == 0 remaining is 0")

// MARK: - Format remaining

check(LiveActivityContentState.formatRemaining(0) == "00:00", "format 0")
check(LiveActivityContentState.formatRemaining(-5) == "00:00", "format negative")
check(LiveActivityContentState.formatRemaining(200) == "03:20", "format 200")
check(LiveActivityContentState.formatRemaining(3600) == "1小时0分", "format 3600")
check(LiveActivityContentState.formatRemaining(4800) == "1小时20分", "format 4800")

// MARK: - Stale date

let referenceNow = Date(timeIntervalSince1970: 5000)
check(
    LiveActivityContentState(endAt: 2000).staleDate(from: referenceNow) == Date(timeIntervalSince1970: 2060),
    "staleDate is endAt + 60s"
)
check(
    LiveActivityContentState().staleDate(from: referenceNow) == referenceNow.addingTimeInterval(900),
    "staleDate fallback is now + 15 min"
)
check(
    LiveActivityContentState(endAt: 0).staleDate(from: referenceNow) == referenceNow.addingTimeInterval(900),
    "staleDate with endAt == 0 falls back to now + 15 min"
)

// MARK: - Launch parameters

let valid = LiveActivityLaunchParameters.parse(query: "style=progress&title=Build&subtitle=CI&progress=0.45&emoji=%F0%9F%9A%80&startAt=1000&endAt=2000")
check(valid != nil, "valid query parses")
check(valid?.style == .progress, "query style")
check(valid?.state.title == "Build", "query title")
check(valid?.state.subtitle == "CI", "query subtitle")
check(valid?.state.progress == 0.45, "query progress")
check(valid?.state.emoji == "🚀", "query emoji percent decoding")
check(valid?.state.startAt == 1000 && valid?.state.endAt == 2000, "query timestamps")

let minimalParams = LiveActivityLaunchParameters.parse(queryItems: [
    URLQueryItem(name: "style", value: "text"),
    URLQueryItem(name: "title", value: "Hello"),
    URLQueryItem(name: "progress", value: "not-a-number"),
    URLQueryItem(name: "startAt", value: "bad"),
    URLQueryItem(name: "endAt", value: "bad"),
])
check(minimalParams != nil, "minimal query items parse")
check(minimalParams?.style == .text, "minimal style")
check(minimalParams?.state.title == "Hello", "minimal title")
check(minimalParams?.state.progress == nil, "invalid Double ignored")
check(minimalParams?.state.startAt == nil && minimalParams?.state.endAt == nil, "invalid Int ignored")
check(minimalParams?.state.subtitle == nil && minimalParams?.state.emoji == nil, "missing optionals nil")

check(LiveActivityLaunchParameters.parse(query: "style=bogus&title=Hi") == nil, "invalid style returns nil")
check(LiveActivityLaunchParameters.parse(query: "title=Hi") == nil, "missing style returns nil")
check(LiveActivityLaunchParameters.parse(queryItems: []) == nil, "empty query returns nil")
check(
    LiveActivityLaunchParameters.parse(queryItems: [URLQueryItem(name: "style", value: " COUNTDOWN ")])?.style == .countdown,
    "query style normalized"
)

print("ALL CHECKS PASSED")
