import Foundation
import UIKit
import SwiftUI
import ObjectiveC.runtime
import CDNCore

@objc(RezkaCDNSwizzleBridge)
@objcMembers
public final class SwizzleBridge: NSObject {
    public static let cdnButtonTag = 948271

    @MainActor
    private static var profileButtonAssocKey: UInt8 = 0
    @MainActor
    private static var didRunLaunchHealthCheck = false

    /// Runs once in the background shortly after HDRezka launches:
    /// pulls latest cdns.json and auto-switches to the fastest live node if the selected node is down.
    public static func startBackgroundHealthCheck() {
        Task { @MainActor in
            guard !didRunLaunchHealthCheck else { return }
            didRunLaunchHealthCheck = true
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            let service = CDNPingService()
            _ = await service.refreshAndFailover()
        }
    }

    public static func rewriteURL(_ url: URL) -> URL {
        guard let selected = CDNStore.shared.selectedHost,
              let rewritten = CDNRewriter.rewriteURL(url, overrideHost: selected) else {
            return url
        }
        CDNStore.shared.recordRewrite(from: rewritten.originalHost, to: selected, count: 1)
        return rewritten.url
    }

    public static func rewriteRequest(_ request: URLRequest) -> URLRequest {
        if request.value(forHTTPHeaderField: "X-RezkaCDN-Internal-Ping") == "1" {
            return request
        }
        guard let url = request.url else { return request }
        let newURL = rewriteURL(url)
        guard newURL != url else { return request }
        var copy = request
        copy.url = newURL
        return copy
    }

    public static func rewritePlaylistData(_ data: Data) -> Data {
        guard data.count > 16, data.count < 2_000_000,
              let selected = CDNStore.shared.selectedHost,
              let text = String(data: data, encoding: .utf8),
              (text.contains("#EXTM3U") || text.localizedCaseInsensitiveContains("voidviral") || text.localizedCaseInsensitiveContains("voidboost")),
              let result = CDNRewriter.rewritePlaylistText(text, overrideHost: selected),
              let outData = result.text.data(using: .utf8) else {
            return data
        }
        if let orig = result.firstOriginalHost {
            CDNStore.shared.recordRewrite(from: orig, to: selected, count: result.count)
        }
        return outData
    }

    public static func rewriteInfuseOpenURL(_ url: URL) -> URL {
        guard let selected = CDNStore.shared.selectedHost,
              let rewritten = CDNRewriter.rewriteInfuseURL(url, overrideHost: selected) else {
            return url
        }
        CDNStore.shared.recordRewrite(from: rewritten.originalHost, to: selected, count: 1)
        return rewritten.url
    }

    /// Returns the persistent blue CDN pill button associated with a Profile navigationItem, if any.
    @MainActor
    public static func associatedProfileButton(for navItem: UINavigationItem) -> UIBarButtonItem? {
        objc_getAssociatedObject(navItem, &profileButtonAssocKey) as? UIBarButtonItem
    }

    @MainActor
    public static func attachSettingsButtonIfNeeded(to vc: UIViewController) {
        // Fast path: already attached
        if vc.navigationItem.leftBarButtonItem?.tag == cdnButtonTag {
            return
        }
        guard isProfileRootScreen(vc) else { return }

        let navItem = vc.navigationItem
        let button: UIBarButtonItem
        if let existing = associatedProfileButton(for: navItem) {
            button = existing
        } else {
            button = makeCDNBarButtonItem(targetVC: vc)
            objc_setAssociatedObject(navItem, &profileButtonAssocKey, button, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }

        navItem.leftBarButtonItem = button
    }

    @MainActor
    private static func isProfileRootScreen(_ vc: UIViewController) -> Bool {
        if vc is UINavigationController || vc is UITabBarController || vc is UIAlertController {
            return false
        }
        let typeName = String(describing: type(of: vc))
        if typeName.contains("CDNSwitcherSheetView") {
            return false
        }

        // Must be the root view controller of its NavigationStack (so pushed Settings / Player / Details never match)
        guard let nav = vc.navigationController,
              nav.viewControllers.first === vc else {
            return false
        }

        // 1. Direct SwiftUI ProfileView hosting controller match
        if typeName.contains("ProfileView") {
            return true
        }

        // 2. Walk up the parent chain to handle SwiftUI TabView wrappers around NavigationStack
        if let tabBar = vc.tabBarController,
           let tabs = tabBar.viewControllers,
           tabs.count >= 3,
           let lastTab = tabs.last {
            var cursor: UIViewController? = nav
            while let node = cursor {
                if node === lastTab {
                    return true
                }
                cursor = node.parent
            }
        }

        // 3. Localized tabBarItem title match on any ancestor in the Profile tab
        let profileTitles: Set<String> = ["профиль", "profile", "профіль"]
        var cursor: UIViewController? = vc
        while let node = cursor {
            if let t = node.tabBarItem?.title?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               profileTitles.contains(t) {
                return true
            }
            if node is UITabBarController { break }
            cursor = node.parent
        }

        return false
    }

    @MainActor
    private static func makeCDNBarButtonItem(targetVC: UIViewController) -> UIBarButtonItem {
        let action = UIAction { [weak targetVC] _ in
            presentCDNSwitcher(from: targetVC)
        }

        var config = UIButton.Configuration.filled()
        var titleAttr = AttributedString("CDN")
        titleAttr.font = .systemFont(ofSize: 13, weight: .semibold)
        titleAttr.foregroundColor = .white
        config.attributedTitle = titleAttr

        let symbolCfg = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        let whiteGlobe = UIImage(systemName: "network", withConfiguration: symbolCfg)?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        config.image = whiteGlobe
        config.imagePadding = 5
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 11, bottom: 6, trailing: 12)
        config.baseBackgroundColor = .systemBlue
        config.baseForegroundColor = .white

        let btn = UIButton(configuration: config, primaryAction: action)
        btn.tintColor = .white
        btn.sizeToFit()

        let item = UIBarButtonItem(customView: btn)
        item.tag = cdnButtonTag

        // iOS 26 Liquid Glass: hide the outer shared glass container so the blue pill has no double border
        if item.responds(to: NSSelectorFromString("setHidesSharedBackground:")) {
            item.setValue(true, forKey: "hidesSharedBackground")
        }
        return item
    }

    @MainActor
    public static func presentCDNSwitcher(from sourceVC: UIViewController?) {
        let presenter = sourceVC ?? topMostViewController()
        guard let presenter else { return }

        var hostingRef: UIViewController?
        let sheetView = CDNSwitcherSheetView {
            hostingRef?.dismiss(animated: true)
        }
        let hosting = UIHostingController(rootView: sheetView)
        hostingRef = hosting
        hosting.modalPresentationStyle = .pageSheet
        if let sheet = hosting.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        presenter.present(hosting, animated: true)
    }

    @MainActor
    private static func topMostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? scenes.first?.windows.first

        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
