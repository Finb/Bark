//
//  BarkAppShortcuts.swift
//  Bark
//
//  Created by huangfeng on 12/30/25.
//  Copyright © 2025 Fin. All rights reserved.
//

import AppIntents

@available(iOS 16, *)
struct BarkAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ReadLatestNotificationIntent(),
            phrases: [
                "Read the latest notification from \(.applicationName)",
                "Read my latest \(.applicationName) notification",
                "What's the latest \(.applicationName) notification",
                "Check the latest \(.applicationName) notification",
                "Tell me the latest \(.applicationName) notification"
            ],
            shortTitle: "readLatestNotification",
            systemImageName: "bell.badge"
        )
    }
}
