//
//  MessageListViewModel.swift
//  Bark
//
//  Created by huangfeng on 2020/11/21.
//  Copyright © 2020 Fin. All rights reserved.
//

import Foundation
import RealmSwift
import RxCocoa
import RxDataSources
import RxSwift

enum MessageListType: Int, Codable {
    // 列表
    case list
    // 分组
    case group
}

enum MessageSourceType {
    /// 全部数据源
    case all
    /// 只查看某一个分组
    case group(String?)
}

class MessageListViewModel: ViewModel, ViewModelType {
    struct Input {
        /// 首次加载
        var initialLoad: Driver<Void>
        /// 刷新
        var refresh: Driver<Void>
        /// 加载更多
        var loadMore: Driver<Void>
        /// 删除
        var itemDelete: Driver<MessageListCellItem>
        /// 删除群组中某一条消息
        var itemDeleteInGroup: Driver<MessageItemModel>
        /// 批量删除
        var delete: Driver<MessageDeleteTimeRange>
        /// 切换群组和列表显示样式
        var groupToggleTap: Driver<Void>
        /// 搜索
        var searchText: Observable<String?>
        /// 重新刷新已加载的页的数据 （最多10页，超过则不刷新）
        var reload: Driver<Void>
    }
    
    struct Output {
        /// 数据源
        var messages: Driver<[MessageSection]>
        /// 刷新控件状态
        var refreshAction: Driver<MJRefreshAction>
        /// 群组过滤
        var type: Driver<MessageListType>
        /// 标题
        var title: Driver<String>
        /// 群组切换按钮是否隐藏
        var groupToggleButtonHidden: Driver<Bool>
        /// 错误提示
        var errorAlert: Driver<String>
    }

    private static let typeKey = "me.fin.messageListType"
    /// 当前显示类型
    private var type: MessageListType = {
        if let t: MessageListType = Settings[MessageListViewModel.typeKey] {
            return t
        }
        return .list
    }() {
        didSet {
            Settings[MessageListViewModel.typeKey] = type
        }
    }
    
    /// 数据源
    private var sourceType: MessageSourceType = .all
    
    /// 当前页数
    private var page = 0
    /// 每页数量
    private let pageCount = 20
    
    /// 全部群组
    private var groups: Results<Message>?
    /// 全部数据（懒加载）
    private var results: Results<Message>?
    
    private var errorAlert: PublishRelay<String> = PublishRelay()
    
    convenience init(sourceType: MessageSourceType) {
        self.init()
        self.sourceType = sourceType
    }
    
    /// 获取筛选后的全部数据源 （懒加载）
    private func getResults(filterGroups: [String?], searchText: String?) -> Results<Message>? {
        do {
            let realm = try Realm()
            var results = realm.objects(Message.self)
                .sorted(byKeyPath: "createDate", ascending: false)
            if filterGroups.count > 0 {
                results = results.filter("group in %@", filterGroups)
            }
            if let text = searchText, text.count > 0 {
                results = results.filter("title CONTAINS[c] %@ OR subtitle CONTAINS[c] %@ OR body CONTAINS[c] %@", text, text, text)
            }
            return results
        } catch {
            // 延迟1秒后触发, 防止事件还没监听
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                self.errorAlert.accept(error.localizedDescription)
            }
        }
        return nil
    }
    
    /// 当前正在搜索的文字
    private var searchText: String = ""

    private func reloadResults(filterGroups: [String?], searchText: String?) {
        self.searchText = searchText ?? ""
        results = getResults(filterGroups: filterGroups, searchText: searchText)
        if case .all = sourceType {
            // 只有显示全部数据源时，才需要获取群组
            groups = getGroups()
        }
    }
    
    /// 获取所有群组（懒加载）
    private func getGroups() -> Results<Message>? {
        if let realm = try? Realm() {
            return realm.objects(Message.self)
                .sorted(byKeyPath: "createDate", ascending: false)
                .distinct(by: ["group"])
        }
        return nil
    }

    /// 获取 message 列表下一页数据
    private func getListNextPage(page: Int, pageCount: Int) -> [MessageListCellItem] {
        guard let result = results else {
            return []
        }
        let startIndex = page * pageCount
        let endIndex = min(startIndex + pageCount, result.count)
        guard endIndex > startIndex else {
            return []
        }
        var messages: [MessageListCellItem] = []
        for i in startIndex..<endIndex {
            // messages.append(result[i].freeze())
            // 不用 freeze 是还没弄明白 freeze 冻结快照释放时机，先直接copy吧
            // copy 是因为 message 可能在被删除后，还会被访问导致闪退
            messages.append(.message(model: MessageItemModel(message: result[i])))
        }
        return messages
    }

    /// 分组排序：置顶分组在前，两段内部保持 groups 原有的时间倒序
    /// - Note: groups 已按 createDate 倒序并做过 distinct，每个元素就是该分组最新的一条消息
    private func getOrderedGroupNames(_ groups: Results<Message>) -> [String?] {
        var pinnedGroups: [String?] = []
        var normalGroups: [String?] = []
        pinnedGroups.reserveCapacity(groups.count)
        normalGroups.reserveCapacity(groups.count)

        let pinSettingManager = GroupPinSettingManager.shared
        for message in groups {
            let group = message.group
            if pinSettingManager.isPinned(group) {
                pinnedGroups.append(group)
            } else {
                normalGroups.append(group)
            }
        }
        pinnedGroups.append(contentsOf: normalGroups)
        return pinnedGroups
    }

    /// 获取 group 列表下一页数据
    private func getGroupNextPage(page: Int, pageCount: Int) -> [MessageListCellItem] {
        guard let groups, let results else {
            return []
        }
        
        let orderedGroupNames = getOrderedGroupNames(groups)
        let startIndex = page * pageCount
        let endIndex = min(startIndex + pageCount, orderedGroupNames.count)
        guard endIndex > startIndex else {
            return []
        }

        var items: [MessageListCellItem] = []
        
        for i in startIndex..<endIndex {
            let group = orderedGroupNames[i]
            let messageResult = getMessages(in: results, group: group)
                
            var messages: [MessageItemModel] = []
            for i in 0..<min(messageResult.count, 5) {
                messages.append(MessageItemModel(message: messageResult[i]))
            }
            if messages.count == 1 {
                // 只有一条，就不要折叠，但保留群组显示模式下的置顶能力
                items.append(.singleGroupMessage(model: messages[0]))
            } else if messages.count > 0 {
                // 多条消息时，折叠显示
                items.append(.messageGroup(name: group ?? "default".localized, totalCount: messageResult.count, messages: messages))
            }
        }
        return items
    }

    /// 使用 groupName 获取 messages
    func getMessages(in results: Results<Message>, group: String?) -> Results<Message> {
        if let group {
            return results.filter("group == %@", group)
        } else {
            return results.filter("group == nil")
        }
    }
    
    private func getPage(page: Int, pageCount: Int) -> [MessageListCellItem] {
        if case .group = self.sourceType {
            // 查看指定分组时，只能按列表查看
            return getListNextPage(page: page, pageCount: pageCount)
        }
        if type == .list || !searchText.isEmpty {
            // 搜索时，也必须按列表查看
            return getListNextPage(page: page, pageCount: pageCount)
        }
        return getGroupNextPage(page: page, pageCount: pageCount)
    }
    
    private func getNextPage() -> [MessageListCellItem] {
        defer {
            page += 1
        }
        return getPage(page: self.page, pageCount: self.pageCount)
    }
    
    func transform(input: Input) -> Output {
        // 标题
        let titleRelay = BehaviorRelay<String>(value: "historyMessage".localized)
        // 数据源
        let messagesRelay = BehaviorRelay<[MessageSection]>(value: [])
        // 刷新操作
        let refreshAction = BehaviorRelay<MJRefreshAction>(value: .none)
        // 切换群组
        let filterGroups: BehaviorRelay<[String?]> = { [weak self] in
            guard let self = self else {
                return BehaviorRelay<[String?]>(value: [])
            }
            if case .group(let name) = self.sourceType {
                return BehaviorRelay<[String?]>(value: [name])
            }
            return BehaviorRelay<[String?]>(value: [])
        }()
        
        // 使用 asyncInstance 调度 searchText，避免阻塞启动
        let searchText = input.searchText
            .startWith("")
            .distinctUntilChanged { $0 == $1 }
            .observe(on: MainScheduler.asyncInstance)
        
        // 切换分组时，更新分组名
        filterGroups
            .subscribe(onNext: { filterGroups in
                if filterGroups.count <= 0 {
                    titleRelay.accept("historyMessage".localized)
                } else {
                    titleRelay.accept(filterGroups.map { $0 ?? "default".localized }.joined(separator: " , "))
                }
            }).disposed(by: rx.disposeBag)
        
        // 切换分组和更改搜索词时，更新数据源
        let queryState = Observable
            .combineLatest(filterGroups, searchText)
            .share(replay: 1, scope: .whileConnected)

        let initialLoad = input.initialLoad.asObservable()
            .map { _ in () }

        // 群组筛选
        let messageTypeChanged = input.groupToggleTap.compactMap { () -> MessageListType? in
            self.type = self.type == .group ? .list : .group
            return self.type
        }

        // 切换分组和下拉刷新时，重新刷新列表
        Observable
            .merge(
                initialLoad,
                input.refresh.asObservable().map { () },
                searchText.skip(1).map { _ in () },
                messageTypeChanged.asObservable().map { _ in () }
            )
            .withLatestFrom(queryState)
            .subscribe(onNext: { [weak self] groups, searchText in
                guard let strongSelf = self else { return }
                strongSelf.reloadResults(filterGroups: groups, searchText: searchText)
                strongSelf.page = 0
                let messages = strongSelf.getNextPage()
                messagesRelay.accept(
                    [MessageSection(header: "model", messages: messages)]
                )
                refreshAction.accept(.endRefresh)
            }).disposed(by: rx.disposeBag)
        
        // 加载更多
        // delay 是为了防止翻到 1+N 页时，切换分组操作（或其他）时会和 loadMore 同时触发，导致 Reentrancy anomaly，
        // APP闪退报 “UITableView is trying to layout cells with a global row ...”。
        input.loadMore.asObservable()
            .delay(.milliseconds(10), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                guard let strongSelf = self else { return }
                let items = strongSelf.getNextPage()
                
                refreshAction.accept(.endLoadmore)
                if var section = messagesRelay.value.first {
                    section.messages.append(contentsOf: items)
                    messagesRelay.accept([section])
                } else {
                    messagesRelay.accept([MessageSection(header: "model", messages: items)])
                }
            }).disposed(by: rx.disposeBag)
        
        // 重新加载已加载的页的数据，最多10页
        // 新消息、分组置顶状态变化等场景都会触发重新加载
        input.reload.drive(onNext: { [weak self] _ in
            guard let self, self.page > 0, self.page <= 10 else { return }
            // 刷新已加载的页的数据
            let messages = self.getPage(page: 0, pageCount: self.page * self.pageCount)
            messagesRelay.accept(
                [MessageSection(header: "model", messages: messages)]
            )
        }).disposed(by: rx.disposeBag)
        
        // 删除message
        input.itemDelete.drive(onNext: { [weak self] item in
            guard let self else { return }
            
            guard var section = messagesRelay.value.first else {
                return
            }
            
            // 根据类型删除数据
            switch item {
            case .message(let model), .singleGroupMessage(let model):
                // 删除数据库对应消息
                Task {
                    do {
                        try await MessageDeletionCoordinator.delete(ids: [model.id])
                    } catch {
                        self.errorAlert.accept(error.localizedDescription)
                    }
                }
                // 删除 cell item
                section.messages.removeAll { cellItem in
                    switch cellItem {
                    case .message(let m), .singleGroupMessage(let m):
                        return m.id == model.id
                    default:
                        return false
                    }
                }
            case .messageGroup(let groupName, _, let messages):
                // 删除数据库中对应分组
                if let first = messages.first {
                    let messageResult: Results<Message>?
                    if let group = first.group {
                        messageResult = self.results?.filter("group == %@", group)
                    } else {
                        messageResult = self.results?.filter("group == nil")
                    }
                    if let messageResult {
                        let messageIds = Array(messageResult.map(\.id))
                        Task {
                            do {
                                try await MessageDeletionCoordinator.delete(ids: messageIds)
                            } catch {
                                self.errorAlert.accept(error.localizedDescription)
                            }
                        }
                    }
                }
                // 删除 cell item
                section.messages.removeAll { cellItem in
                    if case .messageGroup(let name, _, _) = cellItem {
                        return name == groupName
                    }
                    return false
                }
            }
            
            // 应用更改
            messagesRelay.accept([section])
            
        }).disposed(by: rx.disposeBag)
        
        // 删除群组中某一条消息
        input.itemDeleteInGroup.drive(onNext: { [weak self] model in
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    // 等待删除提交后再重建列表，避免读取到未提交的旧数据
                    try await MessageDeletionCoordinator.delete(ids: [model.id])
                } catch {
                    self.errorAlert.accept(error.localizedDescription)
                }
                guard self.page > 0 else { return }
                let messages = self.getPage(page: 0, pageCount: self.page * self.pageCount)
                messagesRelay.accept(
                    [MessageSection(header: "model", messages: messages)]
                )
            }
        }).disposed(by: rx.disposeBag)
        
        // 批量删除
        input.delete.drive(onNext: { [weak self] range in
            guard let self else { return }
            
            guard let messages = self.getResults(filterGroups: filterGroups.value, searchText: nil)?.filter("createDate >= %@ and createDate <= %@ ", range.startDate, range.endDate) else {
                return
            }
            let messageIds = Array(messages.map(\.id))

            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await MessageDeletionCoordinator.delete(ids: messageIds)
                } catch {
                    self.errorAlert.accept(error.localizedDescription)
                }
                // 删除提交后，基于最新数据库数据重建列表快照
                self.page = 0
                messagesRelay.accept([MessageSection(header: "model", messages: self.getNextPage())])
            }
            
        }).disposed(by: rx.disposeBag)
        
        // 查看指定分组时，隐藏分组切换按钮
        let groupToggleButtonHidden = {
            if case .group = self.sourceType {
                return true
            }
            return false
        }()
        
        return Output(
            messages: messagesRelay.asDriver(onErrorJustReturn: []),
            refreshAction: refreshAction.asDriver(),
            type: Driver.merge(messageTypeChanged.asDriver(), Driver.just(self.type)),
            title: titleRelay.asDriver(),
            groupToggleButtonHidden: Driver.just(groupToggleButtonHidden),
            errorAlert: errorAlert.asDriver(onErrorDriveWith: .empty())
        )
    }
}
