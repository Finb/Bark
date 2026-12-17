//
//  MessageSection.swift
//  Bark
//
//  Created by huangfeng on 2020/11/21.
//  Copyright © 2020 Fin. All rights reserved.
//

import Differentiator
import Foundation
import RxCocoa
import RxDataSources

enum MessageListCellItem: Equatable {
    /// 单条消息
    case message(model: MessageItemModel)
    /// 群组显示模式下，单条消息
    case singleGroupMessage(model: MessageItemModel)
    /// 一组消息，可以收缩折叠
    case messageGroup(name: String, totalCount: Int, messages: [MessageItemModel])
    
    // 确定 cell 内部是否需要更新
    static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.message(let l), .message(let r)),
             (.singleGroupMessage(let l), .singleGroupMessage(let r)):
            return l.id == r.id && l.dateText == r.dateText
        case (.messageGroup(let l, _, let lMessages), .messageGroup(let r, _, let rMessages)):
            if l != r {
                return false
            }
            if lMessages.first?.dateText != rMessages.first?.dateText {
                return false
            }
            if lMessages.count != rMessages.count {
                return false
            }
            for (lMessage, rMessage) in zip(lMessages, rMessages) {
                if lMessage.id != rMessage.id {
                    return false
                }
            }
            return true
        default:
            return false
        }
    }
}

extension MessageListCellItem: IdentifiableType {
    typealias Identity = String
    
    // 确定整个 cell 是否删除或替换
    var identity: String {
        switch self {
        case .message(let model), .singleGroupMessage(let model):
            return "list_\(model.id)_\(model.createDate?.timeInterval ?? 0)"
        case .messageGroup(_, _, let messages):
            return "group_\(messages.first?.group ?? "default".localized)_\(messages.first?.createDate?.timeInterval ?? 0)"
        }
    }
}

struct MessageSection {
    var header: String
    var messages: [MessageListCellItem]
}

extension MessageSection: AnimatableSectionModelType {
    typealias Item = MessageListCellItem
    typealias Identity = String
    
    var items: [MessageListCellItem] {
        return self.messages
    }
    
    init(original: MessageSection, items: [MessageListCellItem]) {
        self = original
        self.messages = items
    }
    
    var identity: String {
        return header
    }
}
