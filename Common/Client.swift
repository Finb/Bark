//
//  Client.swift
//  Bark
//
//  Created by huangfeng on 2018/6/25.
//  Copyright © 2018 Fin. All rights reserved.
//

import RxCocoa
import RxSwift
import UIKit
import UserNotifications

enum NotificationLinkRoute {
    case inApp, universalLink, system

    private enum WebScheme: String {
        case http, https
    }

    init(url: URL, inApp: Bool = false) {
        guard let scheme = url.scheme, WebScheme(rawValue: scheme.lowercased()) != nil else {
            self = .system
            return
        }
        self = inApp && url.host?.isEmpty == false ? .inApp : .universalLink
    }
}

class Client: NSObject {
    static let shared = Client()
    override private init() {
        super.init()
    }

    var window: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }

    var currentSnackbarController: BarkSnackbarController? {
        return self.window?.rootViewController as? BarkSnackbarController
    }

    var currentTabBarController: StateRestoringTabBarContr? {
        guard let snackbarController = self.currentSnackbarController else {
            return nil
        }
        if #available(iOS 14, *), UIDevice.current.userInterfaceIdiom == .pad {
            return (snackbarController.rootViewController as? BarkSplitViewController)?.compactController
        } else {
            return snackbarController.rootViewController as? BarkTabBarController
        }
    }

    var currentTabPage: TabPage {
        get {
            guard let tabBarController = self.currentTabBarController else {
                return .unknown
            }
            return TabPage(rawValue: tabBarController.selectedIndex) ?? .unknown
        }
        set {
            guard let tabBarController = self.currentTabBarController else {
                return
            }
            tabBarController.currentSelectedIndex = newValue.rawValue
        }
    }
    
    var deviceToken = BehaviorRelay<String?>(value: nil)
    
    func registerForRemoteNotifications() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge, .criticalAlert], completionHandler: { (_ granted: Bool, _: Error?) in
            if granted {
                dispatch_sync_safely_main_queue {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            } else {
                print("没有打开推送")
            }
        })
    }
    
    @MainActor private var pendingNotificationLink: URL?

    @MainActor
    func openUrl(url: URL, inApp: Bool = false) {
        switch NotificationLinkRoute(url: url, inApp: inApp) {
        case .inApp:
            pendingNotificationLink = url
            presentPendingNotificationLink()
        case .universalLink:
            UIApplication.shared.open(url, options: [UIApplication.OpenExternalURLOptionsKey.universalLinksOnly: true]) { success in
                if !success {
                    // 打不开Universal Link时，则用 safari 打开
                    UIApplication.shared.open(url, options: [:], completionHandler: nil)
                }
            }
        case .system:
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }

    @MainActor
    func presentPendingNotificationLink() {
        guard let url = pendingNotificationLink,
              let root = currentSnackbarController, root.hasAppeared,
              root.view.window?.windowScene?.activationState == .foregroundActive else { return }

        var presenter: UIViewController = root
        while let presented = presenter.presentedViewController {
            presenter = presented
        }
        if let transition = presenter.transitionCoordinator,
           transition.animate(alongsideTransition: nil, completion: { _ in
               DispatchQueue.main.async { self.presentPendingNotificationLink() }
           }) {
            return
        }

        pendingNotificationLink = nil
        guard presenter.viewIfLoaded?.window != nil, !presenter.isBeingDismissed,
              !(presenter is UIAlertController) else {
            openUrl(url: url)
            return
        }
        presenter.present(BarkSFSafariViewController(url: url), animated: true)
    }
}
