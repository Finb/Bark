//
//  ReadNotificationIntents.swift
//  Bark
//
//  Created by huangfeng on 12/30/25.
//  Copyright © 2025 Fin. All rights reserved.
//

import AppIntents
import RealmSwift
import UIKit

struct NotificationRecord: Equatable, Sendable {
    let title: String?
    let subtitle: String?
    let body: String?
    let isMarkdown: Bool
}

enum NotificationReading {
    static func latest(in realm: Realm, now: Date = Date()) -> NotificationRecord? {
        let results = realm.objects(Message.self)
            .filter("expireDate == nil OR expireDate > %@", now)
            .sorted(byKeyPath: "createDate", ascending: false)
        guard let message = results.first else {
            return nil
        }
        return NotificationRecord(
            title: message.title,
            subtitle: message.subtitle,
            body: message.body,
            isMarkdown: message.type == .markdown
        )
    }

    @MainActor
    static func readLatest() async throws -> NotificationRecord? {
        if let appDelegate = UIApplication.shared.delegate as? AppDelegate {
            await appDelegate.processPendingMessages()
        }
        let realm = try await Realm(configuration: kRealmDefaultConfiguration)
        return latest(in: realm)
    }

    static func spokenText(for record: NotificationRecord) -> String? {
        var body = record.body
        if record.isMarkdown, let rawBody = body {
            body = MarkdownParser(configuration: .clear).parse(rawBody).string
        }
        let components = [record.title, record.subtitle, body]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return components.isEmpty ? nil : components.joined(separator: "\n")
    }
}

@available(iOS 16, *)
struct ReadLatestNotificationIntent: AppIntent {
    static var title: LocalizedStringResource = "readLatestNotification"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard let record = try await NotificationReading.readLatest(),
              let text = NotificationReading.spokenText(for: record)
        else {
            return .result(value: "", dialog: "noNotifications")
        }
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}
