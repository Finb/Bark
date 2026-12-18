//
//  MessageTableViewCell.swift
//  Bark
//
//  Created by huangfeng on 2020/5/26.
//  Copyright © 2020 Fin. All rights reserved.
//

import Material
import RxSwift
import SnapKit
import UIKit

/// 单个消息 cell
class MessageTableViewCell: UITableViewCell {
    private let messageView = MessageItemView()
    var message: MessageItemModel? {
        get {
            return messageView.message
        }
        set {
            messageView.message = newValue
        }
    }

    /// 是否置顶（仅群组显示模式下的单条消息使用）
    var isPinned: Bool = false {
        didSet {
            messageView.datePrefix = isPinned ? "pinGroup".localized : nil
        }
    }

    var tapAction: ((_ message: MessageItemModel, _ sourceView: MessageItemView) -> Void)? {
        didSet {
            messageView.tapAction = tapAction
        }
    }

    var shareAction: ((_ items: [Any], _ sourceView: MessageItemView) -> Void)? {
        didSet { messageView.shareAction = shareAction }
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.selectionStyle = .none
        self.backgroundColor = .clear
        self.contentView.backgroundColor = BKColor.background.primary
        self.contentView.addSubview(messageView)
        messageView.snp.makeConstraints { make in
            make.left.top.right.equalToSuperview()
            make.bottom.equalTo(-10)
        }
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// 群组  cell
class MessageGroupTableViewCell: UITableViewCell {
    /// 方便做动画，实际没什么用
    private let panel: UIView = {
        let panel = UIView()
        panel.backgroundColor = BKColor.background.primary
        return panel
    }()

    /// 长按分组卡片弹出操作菜单
    private lazy var contextMenuInteraction = UIContextMenuInteraction(delegate: self)

    /// 消息列表，最多显示 5 条，如果不足5条，多余的会隐藏
    private let messageViews = [
        MessageItemView(),
        MessageItemView(),
        MessageItemView(),
        MessageItemView(),
        MessageItemView()
    ]
    
    /// 群组 header ，包含标题、折叠按钮、清除按钮
    private let groupHeader = MessageGroupHeaderView()
    /// 查看更多按钮，消息数小于等于 5 时会隐藏
    private let moreView = MessageGroupMoreView()
    /// 群组 header top offset 约束
    private var groupHeaderTopConstraint: Constraint? = nil

    /// 是否展开
    var isExpanded: Bool = false {
        didSet {
            refreshViewState()
            refreshLayout()
            self.contentView.layoutIfNeeded()
        }
    }

    /// 是否置顶
    var isPinned: Bool = false {
        didSet {
            refreshPinViewState()
        }
    }
    
    /// 消息列表
    private var messages: [MessageItemModel] = [] {
        didSet {
            for (index, item) in messageViews.enumerated() {
                if index < messages.count {
                    item.message = messages[index]
                    item.isHidden = false
                } else {
                    item.isHidden = true
                }
            }
        }
    }

    /// 剩余消息数量
    private var totalCount: Int = 0 {
        didSet {
            moreView.count = totalCount
        }
    }
    
    /// 群组名
    private var groupName: String? {
        set {
            if let newValue, !newValue.isEmpty {
                groupHeader.groupName = newValue
            } else {
                groupHeader.groupName = "default".localized
            }
        }
        get {
            return groupHeader.groupName
        }
    }
    
    var cellData: (groupName: String?, totalCount: Int, messages: [MessageItemModel])? {
        didSet {
            groupName = cellData?.groupName ?? ""
            totalCount = cellData?.totalCount ?? 0
            messages = cellData?.messages ?? []
        }
    }
    
    /// 折叠事件
    var showLessAction: (() -> Void)? {
        get {
            return groupHeader.showLessAction
        }
        set {
            groupHeader.showLessAction = newValue
        }
    }
    
    /// 清除群组事件
    var clearAction: (() -> Void)? {
        get {
            return groupHeader.clearAction
        }
        set {
            groupHeader.clearAction = newValue
        }
    }

    /// 切换分组置顶状态
    var pinAction: (() -> Void)? = nil
    /// 长按菜单删除分组（需要二次确认）
    var menuDeleteAction: (() -> Void)? = nil
    
    var tapAction: ((_ message: MessageItemModel, _ sourceView: MessageItemView) -> Void)? = nil

    var shareAction: ((_ items: [Any], _ sourceView: MessageItemView) -> Void)?

    /// 查看群组所有消息
    var showGroupMessageAction: ((_ group: String?) -> Void)? = nil
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.selectionStyle = .none
        self.backgroundColor = .clear
        
        self.contentView.addSubview(panel)
        panel.addSubview(groupHeader)
        panel.addSubview(moreView)
        for view in messageViews.reversed() {
            panel.addSubview(view)
        }

        panel.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        panel.addInteraction(contextMenuInteraction)
        
        groupHeader.snp.remakeConstraints { make in
            groupHeaderTopConstraint = make.top.equalToSuperview().offset(0).constraint
            make.left.equalTo(16)
            make.right.equalTo(-16)
        }
        
        moreView.snp.remakeConstraints { make in
            make.bottom.equalToSuperview().offset(-18)
            make.centerX.equalToSuperview()
        }
        
        moreView.addGestureRecognizer(UITapGestureRecognizer())
        moreView.gestureRecognizers?.first?.rx.event.subscribe(onNext: { [weak self] _ in
            self?.showGroupMessageAction?(self?.messages.first?.group)
        }).disposed(by: self.rx.disposeBag)
       
        for view in messageViews {
            view.shareAction = { [weak self] items, sourceView in
                self?.shareAction?(items, sourceView)
            }
            view.tapAction = { [weak self] message, sourceView in
                self?.tapAction?(message, sourceView)
            }
        }
        
        refreshViewState()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// 更新UI
    private func refreshViewState() {
        groupHeader.alpha = isExpanded ? 1 : 0
        refreshPinViewState()
        
        self.messageViews.first?.panel.isUserInteractionEnabled = isExpanded
        self.contentView.gestureRecognizers?.first?.isEnabled = !isExpanded
        
        for (index, view) in messageViews.enumerated() {
            if isExpanded {
                view.maskAlpha = 0
            } else {
                view.maskAlpha = index == 0 ? 0 : CGFloat(index + 1) * 0.01
            }
        }
    }

    /// 只有收缩的置顶分组才在时间前显示「置顶」
    private func refreshPinViewState() {
        messageViews[0].datePrefix = (isPinned && !isExpanded) ? "pinGroup".localized : nil
    }

    /// 更新布局
    private func refreshLayout() {
        // 调整 header 位置
        groupHeaderTopConstraint?.update(offset: isExpanded ? 0 : 15)
        
        // 最大显示 5 条消息， 也就是 messageViews.count
        let maxCount = min(self.messages.count, self.messageViews.count)
        
        // 清除旧的约束
        for view in messageViews {
            view.snp.removeConstraints()
        }
        
        for (index, item) in messageViews.enumerated() {
            if index >= maxCount {
                break
            }
            
            item.snp.remakeConstraints { make in
                make.left.right.equalToSuperview()
                if isExpanded {
                    item.isShowSubviews = true
                    
                    if index == 0 {
                        make.top.equalTo(groupHeader.snp.bottom).offset(8)
                    } else {
                        make.top.equalTo(messageViews[index - 1].snp.bottom).offset(8)
                    }
                    if index == maxCount - 1 {
                        make.bottom.equalTo(moreView.snp.top).offset(-18)
                    }
                    item.transform = .identity
                } else {
                    if index == 0 {
                        make.top.equalToSuperview()
                        
                        item.isShowSubviews = true
                        item.transform = .identity
                        
                    } else {
                        // 底部边缘最多额外再显示1条消息
                        make.bottom.equalTo(messageViews[0].snp.bottom).offset(min(index * 8, 1 * 8))
                        make.height.equalTo(40)
                        
                        item.isShowSubviews = false
                        // 根据 index 逐渐缩小
                        let scale = 1 - CGFloat(index) * 0.04
                        item.transform = CGAffineTransform(scaleX: scale, y: 1)
                    }
                    if index == maxCount - 1 {
                        make.bottom.equalToSuperview().offset(-8)
                    }
                }
            }
        }
    }
}

extension MessageGroupTableViewCell: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        // 只有收缩的分组才支持长按操作
        guard !isExpanded, cellData != nil else { return nil }

        let isPinned = self.isPinned

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let pinMenuAction = UIAction(
                title: (isPinned ? "unpinGroup" : "pinGroup").localized,
                image: UIImage(systemName: isPinned ? "pin.slash" : "pin")
            ) { _ in
                self?.pinAction?()
            }

            let removeAction = UIAction(
                title: "removeMessage".localized,
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                // 删除前需要用户确认
                self?.menuDeleteAction?()
            }

            return UIMenu(children: [pinMenuAction, removeAction])
        }
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        // 只让叠放的卡片参与浮起动画，排除 cell 的空白区域
        let frontCard = messageViews[0].panel
        let frontRect = frontCard.convert(frontCard.bounds, to: panel)
        let visiblePath = UIBezierPath(
            roundedRect: frontRect,
            cornerRadius: frontCard.layer.cornerRadius
        )

        // 把下面露出的那张卡片也合进预览范围
        let backCard = messageViews[1].panel
        if !messageViews[1].isHidden {
            let backRect = backCard.convert(backCard.bounds, to: panel)
            visiblePath.append(UIBezierPath(
                roundedRect: backRect,
                cornerRadius: backCard.layer.cornerRadius
            ))
        }

        let parameters = UIPreviewParameters()
        parameters.backgroundColor = .clear
        parameters.visiblePath = visiblePath
        return UITargetedPreview(view: panel, parameters: parameters)
    }
}
