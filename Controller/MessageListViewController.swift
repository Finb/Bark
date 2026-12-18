//
//  MessageListViewController.swift
//  Bark
//
//  Created by huangfeng on 2020/5/25.
//  Copyright © 2020 Fin. All rights reserved.
//

import Material
import MJRefresh
import RealmSwift
import RxCocoa
import RxDataSources
import RxSwift
import UIKit
import UniformTypeIdentifiers

class MessageListViewController: BaseViewController<MessageListViewModel> {
    lazy var deleteButton: UIBarButtonItem = {
        if #available(iOS 14.0, *) {
            var menuElements = [UIMenuElement]()
            for range in [MessageDeleteTimeRange.lastHour, .today, .todayAndYesterday, .lastMonth, .allTime] {
                let action = UIAction(title: range.string) { [weak self] _ in
                    self?.clearAlert(range)
                }
                menuElements.append(action)
            }
            
            var subMenuElements = [UIMenuElement]()
            for range in [MessageDeleteTimeRange.beforeOneHour, .beforeToday, .beforeYesterday, .beforeOneMonth] {
                let action = UIAction(title: range.string) { [weak self] _ in
                    self?.clearAlert(range)
                }
                subMenuElements.append(action)
            }
            menuElements.append(UIMenu(title: "more".localized, children: subMenuElements))

            let addNewMenu = UIMenu(
                title: "clearFrom".localized,
                children: menuElements
            )
            let item = UIBarButtonItem(image: UIImage(named: "baseline_delete_outline_black_24pt"), menu: addNewMenu)
            item.accessibilityLabel = "clear".localized
            return item
        } else {
            let btn = BKButton()
            btn.setImage(UIImage(named: "baseline_delete_outline_black_24pt"), for: .normal)
            btn.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
            btn.accessibilityLabel = "clear".localized
            return UIBarButtonItem(customView: btn)
        }
        
    }()
    
    let groupButton: UIBarButtonItem = {
        let btn = BKButton()
        btn.setImage(UIImage(named: "group_expand")?.withRenderingMode(.alwaysTemplate), for: .normal)
        btn.setImage(UIImage(named: "group_collapse")?.withRenderingMode(.alwaysTemplate), for: .selected)
        btn.imageView?.tintColor = BKColor.black
        btn.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        btn.accessibilityLabel = "toggle".localized
        return UIBarButtonItem(customView: btn)
    }()
    
    lazy var tableView: UITableView = {
        let tableView = UITableView()
        tableView.separatorStyle = .none
        tableView.backgroundColor = BKColor.background.primary
        tableView.register(MessageTableViewCell.self, forCellReuseIdentifier: "\(MessageTableViewCell.self)")
        tableView.register(MessageGroupTableViewCell.self, forCellReuseIdentifier: "\(MessageGroupTableViewCell.self)")
        tableView.rx.setDelegate(self).disposed(by: rx.disposeBag)
        tableView.mj_footer = MJRefreshAutoFooter()
        tableView.dragInteractionEnabled = false
        
        return tableView
    }()
    
    /// 展开的群组
    private var expandedGroup: Set<String> = []
    /// 下拉刷新标记字段
    private var canRefresh = true
    
    /// 群组中删除消息的事件流
    private let itemDeleteInGroupRelay = PublishRelay<MessageItemModel>()
    /// 下拉刷新事件流
    private let refreshRelay = PublishRelay<Void>()
    /// 首次加载事件流
    private let initialLoadRelay = PublishRelay<Void>()
    /// 重新刷新已加载的页的数据 （最多10页）
    private let reloadRelay = PublishRelay<Void>()
    /// 按时间范围清除消息事件流
    private let clearRelay = PublishRelay<MessageDeleteTimeRange>()
    /// 首屏加载过渡动画
    private let initialLoadingView = MessageListSkeletonView()
    private var hasFinishedInitialLoadingTransition = false

    override func makeUI() {
        navigationItem.searchController = UISearchController(searchResultsController: nil)
        navigationItem.searchController?.obscuresBackgroundDuringPresentation = false
        navigationItem.searchController?.delegate = self
        
        if #available(iOS 26.0, *) {
            navigationItem.preferredSearchBarPlacement = .integratedButton
            self.tableView.contentInset = UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)
        }
        
        self.view.addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        self.view.addSubview(initialLoadingView)
        initialLoadingView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        if #available(iOS 14.0, *) {
            // iOS 14 以上，使用 UIMenu
        } else {
            // 使用 UIAlertController
            subscribeDeleteTap()
        }
        
        // 点击tab按钮，回到顶部
        Client.shared.currentTabBarController?
            .tabBarItemDidClick
            .filter { $0 == .messageHistory }
            .subscribe(onNext: { [weak self] _ in
                self?.scrollToTop()
            }).disposed(by: self.rx.disposeBag)
        
        Observable.merge(
            NotificationCenter.default.rx
                .notification(UIApplication.willEnterForegroundNotification),
            NotificationCenter.default.rx
                .notification(kBarkMessagesDidChangeNotification)
        )
        // 防止重复加载
        // 另外顺便延迟0.5秒，需要等待数据库 Results 更新到最新数据集，否则可能新推送没有显示出来。
        .debounce(.milliseconds(500), scheduler: MainScheduler.instance)
        .subscribe(onNext: { [weak self] _ in
            // 默认加载未完成前，不执行刷新，避免重复刷新
            guard let self, self.hasFinishedInitialLoadingTransition else { return }
            self.reloadRelay.accept(())
        }).disposed(by: rx.disposeBag)
        
        // 点击群组消息，展开群
        tableView.rx.itemSelected.subscribe(onNext: { [weak self] indexPath in
            guard let self else { return }
            if let cell = self.tableView.cellForRow(at: indexPath) as? MessageGroupTableViewCell {
                if !cell.isExpanded {
                    UIView.animate(withDuration: 0.6, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2) {
                        self.tableView.performBatchUpdates {
                            cell.isExpanded = true
                        }
                    }
                    if let groupName = cell.cellData?.groupName {
                        self.expandedGroup.insert(groupName)
                    }
                }
            }
        }).disposed(by: rx.disposeBag)
    }

    // tableView 数据源
    private lazy var dataSource = RxTableViewSectionedAnimatedDataSource<MessageSection>(
        animationConfiguration: AnimationConfiguration(
            insertAnimation: .none,
            reloadAnimation: .none,
            deleteAnimation: .left
        ),
        configureCell: { [weak self] _, tableView, _, item -> UITableViewCell in
            guard let self else { return UITableViewCell() }
            
            switch item {
            case .message(let message), .singleGroupMessage(let message):
                guard let cell = tableView.dequeueReusableCell(withIdentifier: "\(MessageTableViewCell.self)") as? MessageTableViewCell else {
                    return UITableViewCell()
                }
                cell.shareAction = { [weak self] items, sourceView in
                    self?.shareMessage(items: items, sourceView: sourceView)
                }
                cell.tapAction = { [weak self, weak cell] message, sourceView in
                    guard let self, let cell else { return }
                    self.alertMessage(message: message, sourceView: sourceView, sourceCell: cell)
                }
                cell.message = message
                if case .singleGroupMessage = item {
                    cell.isPinned = GroupPinSettingManager.shared.isPinned(message.group)
                } else {
                    cell.isPinned = false
                }
                return cell
            case .messageGroup(let title, let totalCount, let messages):
                guard let cell = tableView.dequeueReusableCell(withIdentifier: "\(MessageGroupTableViewCell.self)") as? MessageGroupTableViewCell else {
                    return UITableViewCell()
                }
                cell.showLessAction = { [weak self, weak cell] in
                    guard let self else { return }
                    UIView.animate(withDuration: 0.6, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2) {
                        self.tableView.performBatchUpdates {
                            cell?.isExpanded = false
                        }
                        if let groupName = cell?.cellData?.groupName {
                            self.expandedGroup.remove(groupName)
                        }
                    }
                }
                cell.showGroupMessageAction = { [weak self] group in
                    let viewModel = MessageListViewModel(sourceType: .group(group))
                    let controller = MessageListViewController(viewModel: viewModel)
                    self?.navigationController?.pushViewController(controller, animated: true)
                }
                cell.clearAction = { [weak self, weak cell] in
                    guard let self, let cell, let indexPath = self.tableView.indexPath(for: cell) else { return }
                    self.tableView.dataSource?.tableView?(self.tableView, commit: .delete, forRowAt: indexPath)
                }
                cell.shareAction = { [weak self] items, sourceView in
                    self?.shareMessage(items: items, sourceView: sourceView)
                }
                cell.tapAction = { [weak self, weak cell] message, sourceView in
                    guard let self, let cell else { return }
                    self.alertMessage(message: message, sourceView: sourceView, sourceCell: cell)
                }
                cell.cellData = (title, totalCount, messages)
                cell.isPinned = GroupPinSettingManager.shared.isPinned(messages.first?.group)
                let group = messages.first?.group
                cell.pinAction = { [weak self, weak cell] in
                    guard let self, let cell else { return }
                    cell.isPinned = self.togglePin(group: group)
                }
                cell.menuDeleteAction = { [weak self, weak cell] in
                    guard let self, let cell, let indexPath = self.tableView.indexPath(for: cell) else { return }
                    self.requestDelete(at: indexPath)
                }
                cell.isExpanded = self.expandedGroup.contains(title)
                return cell
            }

        }, canEditRowAtIndexPath: { _, _ in
            true
        }
    )
    
    override func bindViewModel() {
        guard let groupBtn = groupButton.customView as? BKButton else {
            return
        }
        
        let output = viewModel.transform(
            input: MessageListViewModel.Input(
                initialLoad: initialLoadRelay.asDriver(onErrorDriveWith: .empty()),
                refresh: refreshRelay.asDriver(onErrorDriveWith: .empty()),
                loadMore: tableView.mj_footer!.rx.refresh.asDriver(),
                itemDelete: tableView.rx.modelDeleted(MessageListCellItem.self).asDriver(),
                itemDeleteInGroup: itemDeleteInGroupRelay.asDriver(onErrorDriveWith: .empty()),
                delete: clearRelay.asDriver(onErrorDriveWith: .empty()),
                groupToggleTap: groupBtn.rx.tap.asDriver(),
                searchText: navigationItem.searchController!.searchBar.rx.text.asObservable(),
                reload: reloadRelay.asDriver(onErrorDriveWith: .empty())
            ))
        
        // tableView 刷新状态
        output.refreshAction
            .drive(tableView.rx.refreshAction)
            .disposed(by: rx.disposeBag)
        
        output.messages
            .drive(tableView.rx.items(dataSource: dataSource))
            .disposed(by: rx.disposeBag)

        output.messages
            .asObservable()
            .skip(1)
            .take(1)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.finishInitialLoadingTransition()
            }).disposed(by: rx.disposeBag)
        
        // 选择群组
        output.type
            .drive(onNext: { [weak self] type in
                (self?.groupButton.customView as? UIButton)?.isSelected = type == .group
            }).disposed(by: rx.disposeBag)
        
        // 标题
        output.title
            .drive(self.navigationItem.rx.title).disposed(by: rx.disposeBag)
        
        // 数据库初始化出错错误提示
        output.errorAlert
            .drive(onNext: { [weak self] error in
                self?.finishInitialLoadingTransition()
                let alertController = UIAlertController(title: "Error", message: error, preferredStyle: .alert)
                alertController.addAction(UIAlertAction(title: "Copy2".localized, style: .default, handler: { _ in
                    UIPasteboard.general.string = error
                }))
                alertController.addAction(UIAlertAction(title: "Cancel".localized, style: .cancel, handler: nil))
                self?.present(alertController, animated: true, completion: nil)
            }).disposed(by: rx.disposeBag)
        
        output.groupToggleButtonHidden
            .drive(onNext: { [weak self] isHidden in
                guard let self else { return }
                var items = [deleteButton]
                if !isHidden {
                    items.append(groupButton)
                }
                navigationItem.setBarButtonItems(items: items, position: .right)
            }).disposed(by: rx.disposeBag)

        Task { [weak self] in
            await (UIApplication.shared.delegate as? AppDelegate)?.waitForInitialPendingMessages()
            await MainActor.run {
                self?.initialLoadRelay.accept(())
            }
        }
    }
    
    private func subscribeDeleteTap() {
        guard let deleteBtn = deleteButton.customView as? BKButton else {
            return
        }
        deleteBtn.rx.tap.subscribe(onNext: { [weak self] _ in
            guard let self else { return }
            
            let alertController = UIAlertController(title: nil, message: "clearFrom".localized, preferredStyle: .actionSheet)
            alertController.addAction(UIAlertAction(title: "lastHour".localized, style: .default, handler: { [weak self] _ in
                self?.clearAlert(.lastHour)
            }))
            alertController.addAction(UIAlertAction(title: "today".localized, style: .default, handler: { [weak self] _ in
                self?.clearAlert(.today)
            }))
            alertController.addAction(UIAlertAction(title: "todayAndYesterday".localized, style: .default, handler: { [weak self] _ in
                self?.clearAlert(.todayAndYesterday)
            }))
            alertController.addAction(UIAlertAction(title: "allTime".localized, style: .default, handler: { [weak self] _ in
                self?.clearAlert(.allTime)
            }))
            alertController.addAction(UIAlertAction(title: "Cancel".localized, style: .cancel, handler: nil))
            if UIDevice.current.userInterfaceIdiom == .pad {
                alertController.modalPresentationStyle = .popover
                if #available(iOS 16.0, *) {
                    alertController.popoverPresentationController?.sourceItem = self.deleteButton
                } else {
                    alertController.popoverPresentationController?.barButtonItem = self.deleteButton
                }
            }
            self.navigationController?.present(alertController, animated: true, completion: nil)
        }).disposed(by: rx.disposeBag)
    }
    
    func clearAlert(_ range: MessageDeleteTimeRange) {
        let alertController = UIAlertController(title: nil, message: "\("clearFrom".localized)\n\(range.string)", preferredStyle: .alert)
        alertController.addAction(UIAlertAction(title: "clear".localized, style: .destructive, handler: { [weak self] _ in
            self?.clearRelay.accept(range)
        }))
        alertController.addAction(UIAlertAction(title: "Cancel".localized, style: .cancel, handler: nil))
        self.navigationController?.present(alertController, animated: true, completion: nil)
    }

    /// 切换分组置顶状态，并刷新列表顺序，返回切换后的状态
    @discardableResult
    private func togglePin(group: String?) -> Bool {
        let isPinned = GroupPinSettingManager.shared.toggle(group)
        DispatchQueue.main.async { [weak self] in
            self?.reloadRelay.accept(())
        }
        return isPinned
    }

    /// 删除指定行。单条消息直接删除，分组删除前需要用户确认（和左滑删除保持一致）
    /// - Parameter completion: 删除结果，左滑删除用于关闭左滑菜单
    private func requestDelete(at indexPath: IndexPath, completion: ((Bool) -> Void)? = nil) {
        guard let cell = tableView.cellForRow(at: indexPath) else { return }

        // 单条消息直接删除，不弹出提示
        if cell is MessageTableViewCell {
            tableView.dataSource?.tableView?(tableView, commit: .delete, forRowAt: indexPath)
            completion?(true)
            return
        }

        let alertView = UIAlertController(title: nil, message: "removeNotice".localized, preferredStyle: .alert)
        alertView.addAction(UIAlertAction(title: "removeMessage".localized, style: .destructive, handler: { [weak self] _ in
            guard let self else { return }
            self.tableView.dataSource?.tableView?(self.tableView, commit: .delete, forRowAt: indexPath)
            completion?(true)
        }))
        alertView.addAction(UIAlertAction(title: "Cancel".localized, style: .cancel, handler: { _ in
            completion?(false)
        }))
        present(alertView, animated: true, completion: nil)
    }
    
    private func shareMessage(items: [Any], sourceView: MessageItemView) {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // An anchor is required for the iPad share-sheet popover.
        controller.popoverPresentationController?.sourceView = sourceView
        controller.popoverPresentationController?.sourceRect = sourceView.bounds
        present(controller, animated: true)
    }

    private func alertMessage(message: MessageItemModel, sourceView: MessageItemView, sourceCell: UITableViewCell) {
        let alertController = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        
        // 复制
        alertController.addAction(UIAlertAction(title: "Copy2".localized, style: .default, handler: { [weak self]
            (_: UIAlertAction) in
                if #available(iOS 14.0, *) {
                    var items = [[String: Any]]()
                    items.append([UTType.utf8PlainText.identifier: message.attributedText?.string ?? ""])
                    if let image = sourceView.imageView.image {
                        items.append([UTType.image.identifier: image])
                    }
                    UIPasteboard.general.items = items
                } else {
                    UIPasteboard.general.string = message.attributedText?.string ?? ""
                }
                self?.showSnackbar(text: "Copy".localized)
        }))
        // 删除
        alertController.addAction(UIAlertAction(title: "removeMessage".localized, style: .destructive, handler: { [weak self]
            (_: UIAlertAction) in
                guard let self, let indexPath = self.tableView.indexPath(for: sourceCell) else { return }
                if sourceCell is MessageTableViewCell {
                    // 单个消息，把cell删除
                    self.tableView.dataSource?.tableView?(self.tableView, commit: .delete, forRowAt: indexPath)
                } else if sourceCell is MessageGroupTableViewCell {
                    // 群组消息，只能删除群组中需删除的消息
                    self.itemDeleteInGroupRelay.accept(message)
                }
        }))
        // 取消
        alertController.addAction(UIAlertAction(title: "Cancel".localized, style: .cancel, handler: { _ in }))
        
        if UIDevice.current.userInterfaceIdiom == .pad {
            alertController.popoverPresentationController?.sourceView = sourceView.superview
            alertController.popoverPresentationController?.sourceRect = sourceView.frame
            alertController.modalPresentationStyle = .popover
        }
        
        self.navigationController?.present(alertController, animated: true, completion: nil)
    }
    
    private func scrollToTop() {
        if self.tableView.visibleCells.count > 0 {
            self.tableView.scrollToRow(at: IndexPath(row: 0, section: 0), at: .top, animated: true)
        }
    }

    private func finishInitialLoadingTransition() {
        guard !hasFinishedInitialLoadingTransition else { return }
        hasFinishedInitialLoadingTransition = true

        guard self.initialLoadingView.superview != nil else {
            return
        }

        UIView.animate(
            withDuration: 0.26,
            delay: 0,
            options: [.beginFromCurrentState, .curveEaseOut]
        ) {
            self.initialLoadingView.alpha = 0
        } completion: { _ in
            self.initialLoadingView.removeFromSuperview()
        }
    }
}

extension MessageListViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let deleteAction = UIContextualAction(style: .destructive, title: "removeMessage".localized) { [weak self] _, _, actionPerformed in
            guard let self else { return }
            self.requestDelete(at: indexPath, completion: actionPerformed)
        }
        var actions: [UIContextualAction] = [deleteAction]

        if let pinAction = pinAction(for: indexPath) {
            actions.append(pinAction)
        }

        return UISwipeActionsConfiguration(actions: actions)
    }

    /// 置顶左滑操作：多条分组和群组显示模式下的单条消息支持
    private func pinAction(for indexPath: IndexPath) -> UIContextualAction? {
        switch dataSource[indexPath] {
        case .messageGroup(_, _, let messages):
            guard let cell = tableView.cellForRow(at: indexPath) as? MessageGroupTableViewCell else { return nil }
            return makePinAction(group: messages.first?.group, isPinned: cell.isPinned) { [weak cell] in
                cell?.isPinned = $0
            }
        case .singleGroupMessage(let model):
            guard let cell = tableView.cellForRow(at: indexPath) as? MessageTableViewCell else { return nil }
            return makePinAction(group: model.group, isPinned: cell.isPinned) { [weak cell] in
                // 防止左滑菜单打开期间外部 reload 导致 cell 被复用
                guard let cell, cell.message?.id == model.id else { return }
                cell.isPinned = $0
            }
        case .message:
            return nil
        }
    }

    private func makePinAction(group: String?, isPinned: Bool, onToggle: @escaping (Bool) -> Void) -> UIContextualAction {
        let action = UIContextualAction(
            style: .normal,
            title: (isPinned ? "unpinGroup" : "pinGroup").localized
        ) { [weak self] _, _, actionPerformed in
            guard let self else {
                actionPerformed(false)
                return
            }
            onToggle(self.togglePin(group: group))
            actionPerformed(true)
        }
        action.backgroundColor = BKColor.blue.base
        return action
    }
}

extension MessageListViewController: UISearchControllerDelegate {
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        if self.navigationItem.searchController?.searchBar.isFirstResponder == true {
            self.navigationItem.searchController?.searchBar.resignFirstResponder()
        }
    }

    func willDismissSearchController(_ searchController: UISearchController) {
        if !searchController.searchBar.isFirstResponder {
            /*
             searchBar 不在焦点时，点击搜索框右边的取消按钮时，不会触发 searchBar.rx.text 更改事件
             searchBar.rx.text 将一直保留为最后的文本
             但我们预期是要更新为 nil 的，因为再次点击searchBar，searchBar.text 显示的是 nil
             可能对用户造成困惑，搜索框里没有输入任何keyword，但消息列表却被错误的keyword过滤了
             
             另外直接给 text 赋值，并不能触发 searchBar.rx.text，
             需要手动发送一下actions
             */
            searchController.searchBar.searchTextField.text = nil
            searchController.searchBar.searchTextField.sendActions(for: .editingDidEnd)
        }
    }
    
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let offset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        if offset <= -10 && canRefresh {
            // 触发下拉刷新，并震动
            canRefresh = false
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            refreshRelay.accept(())
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        let offset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        if offset >= 0 && !canRefresh {
            canRefresh = true
        }
    }
}
