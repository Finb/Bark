import ActivityKit
import Foundation

@available(iOS 16.1, *)
struct LiveActivityAttributes: ActivityAttributes {
    typealias ContentState = LiveActivityContentState
    var style: String
    init(style: String) { self.style = style }
    init(style: LiveActivityStyle) { self.style = style.rawValue }
    var resolvedStyle: LiveActivityStyle { LiveActivityStyle(raw: style) }
}
