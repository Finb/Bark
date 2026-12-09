//
//  WidgetHistorySnapshotSupport.swift
//  Bark
//
//  Created by OpenCode on 2026/3/23.
//

import Foundation
#if canImport(RealmSwift)
import RealmSwift
#endif

extension WidgetHistoryMessage {
    init(id: String,
         group: String?,
         title: String?,
         subtitle: String?,
         body: String?,
         bodyType: String?,
         image: String?,
         createDate: Date)
    {
        let normalizedBody: String?
        if let body, bodyType == "markdown" {
            normalizedBody = MarkdownParser(configuration: MarkdownParser.Configuration.clear)
                .parse(body)
                .string
                .replacingOccurrences(of: "\n\n+", with: "\n", options: .regularExpression)
        } else {
            normalizedBody = body
        }

        self.init(id: id,
                  group: group,
                  title: title,
                  subtitle: subtitle,
                  body: normalizedBody,
                  image: image,
                  createDate: createDate)
    }

#if canImport(RealmSwift)
    init(message: Message) {
        self.init(id: message.id,
                  group: message.group,
                  title: message.title,
                  subtitle: message.subtitle,
                  body: message.body,
                  bodyType: message.bodyType,
                  image: message.image,
                  createDate: message.createDate ?? Date())
    }
#endif
}

#if canImport(RealmSwift)
extension Realm {
    func widgetSnapshotItems(limit: Int = WidgetHistoryConstants.snapshotRetentionLimit) -> [WidgetHistoryMessage] {
        let now = Date()
        return objects(Message.self)
            .filter("expireDate == nil OR expireDate > %@", now)
            .sorted(byKeyPath: "createDate", ascending: false)
            .prefix(limit)
            .map { WidgetHistoryMessage(message: $0) }
    }
}
#endif
