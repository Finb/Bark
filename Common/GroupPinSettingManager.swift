//
//  GroupPinSettingManager.swift
//  Bark
//
//  Created by huangfeng on 2026/12/15.
//  Copyright © 2026 Fin. All rights reserved.
//

import Foundation

/// 保存各分组的置顶状态，只由主 App 使用
final class GroupPinSettingManager {
    static let shared = GroupPinSettingManager()

    private let storageKey = BarkSettingKey.pinnedGroups
    /// 置顶分组名集合，空字符串代表默认分组
    private var pinnedGroupNames: Set<String>

    private init() {
        let savedNames: [String] = Settings[storageKey] ?? []
        self.pinnedGroupNames = Set(savedNames)
    }

    func isPinned(_ group: String?) -> Bool {
        return pinnedGroupNames.contains(Self.key(for: group))
    }

    /// 切换置顶状态，返回切换后的状态
    @discardableResult
    func toggle(_ group: String?) -> Bool {
        let key = Self.key(for: group)
        let wasPinned = pinnedGroupNames.remove(key) != nil
        if !wasPinned {
            pinnedGroupNames.insert(key)
        }
        Settings[storageKey] = Array(pinnedGroupNames)
        return !wasPinned
    }

    /// 直接用分组名作为 key，空字符串代表默认分组（nil 和空字符串共享同一置顶状态）
    private static func key(for group: String?) -> String {
        guard let group, !group.isEmpty else {
            return ""
        }
        return group
    }
}
