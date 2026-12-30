//
//  NotificationReadingTests.swift
//  BarkTests
//
//  Created by huangfeng on 12/30/25.
//  Copyright © 2025 Fin. All rights reserved.
//

@testable import Bark
import RealmSwift
import Testing

@MainActor
struct NotificationReadingTests {
    private func makeRealm() throws -> Realm {
        var configuration = Realm.Configuration()
        configuration.inMemoryIdentifier = UUID().uuidString
        configuration.objectTypes = [Message.self]
        return try Realm(configuration: configuration)
    }

    private func makeMessage(
        id: String = UUID().uuidString,
        title: String? = nil,
        subtitle: String? = nil,
        body: String? = nil,
        bodyType: String? = nil,
        createDate: Date = Date(),
        expireDate: Date? = nil
    ) -> Message {
        let message = Message()
        message.id = id
        message.title = title
        message.subtitle = subtitle
        message.body = body
        message.bodyType = bodyType
        message.createDate = createDate
        message.expireDate = expireDate
        return message
    }

    @Test("获取最新消息时跳过过期消息")
    func latestSkipsExpired() throws {
        let realm = try makeRealm()
        let now = Date()
        try realm.write {
            realm.add(makeMessage(title: "newer expired", createDate: now.addingTimeInterval(10), expireDate: now.addingTimeInterval(-1)))
            realm.add(makeMessage(title: "newest", createDate: now))
            realm.add(makeMessage(title: "older", createDate: now.addingTimeInterval(-10)))
        }

        let record = NotificationReading.latest(in: realm, now: now)
        #expect(record?.title == "newest")
    }

    @Test("空数据库返回 nil")
    func latestEmptyRealm() throws {
        let realm = try makeRealm()
        #expect(NotificationReading.latest(in: realm, now: Date()) == nil)
    }

    @Test("最新消息保留 markdown 类型")
    func latestReadsMarkdownType() throws {
        let realm = try makeRealm()
        let now = Date()
        try realm.write {
            realm.add(makeMessage(body: "**bold**", bodyType: Message.BodyType.markdown.rawValue, createDate: now))
        }

        let record = NotificationReading.latest(in: realm, now: now)
        #expect(record?.isMarkdown == true)
        #expect(record.flatMap { NotificationReading.spokenText(for: $0) } == "bold")
    }

    @Test("朗读文本拼接并跳过空字段")
    func spokenTextJoining() {
        let record = NotificationRecord(title: "Title", subtitle: "  ", body: " Body ", isMarkdown: false)
        #expect(NotificationReading.spokenText(for: record) == "Title\nBody")
        #expect(NotificationReading.spokenText(for: NotificationRecord(title: nil, subtitle: nil, body: "", isMarkdown: false)) == nil)
    }

    @Test("markdown 正文转换为纯文本")
    func spokenTextStripsMarkdown() {
        let markdown = NotificationRecord(title: "Title", subtitle: nil, body: "**bold**", isMarkdown: true)
        #expect(NotificationReading.spokenText(for: markdown) == "Title\nbold")

        let plainText = NotificationRecord(title: nil, subtitle: nil, body: "**bold**", isMarkdown: false)
        #expect(NotificationReading.spokenText(for: plainText) == "**bold**")
    }
}
