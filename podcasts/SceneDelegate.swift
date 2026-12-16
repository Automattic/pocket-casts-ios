import JLRoutes
import UIKit
import PocketCastsUtils

class SceneDelegate: UIResponder, UISceneDelegate, UIWindowSceneDelegate {
    var window: UIWindow?

    /// Whether the window shows the app rather than the startup screen.
    private var isShowingMainInterface = false
    private var mainInterfaceActions: [() -> Void] = []

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }

        let window = UIWindow(windowScene: windowScene)
        self.window = window
        if AppStartup.shared.isReady {
            window.rootViewController = MainTabBarController()
            isShowingMainInterface = true
        } else {
            let startupViewController = AppStartupViewController()
            window.rootViewController = startupViewController
            AppStartup.shared.whenReady { [weak self] in
                self?.showMainInterface(in: window, replacing: startupViewController)
            }
        }

        // Capture the system style before applying any window-level override so the
        // initial value reflects the actual system, not our override.
        Theme.systemIsDark = (windowScene.traitCollection.userInterfaceStyle == .dark)
        window.applyInterfaceStyleForActiveTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: Constants.Notifications.themeChanged, object: nil)

        window.makeKeyAndVisible()

        whenMainInterfaceShown { [weak self] in
            if let shortcutItem = connectionOptions.shortcutItem {
                self?.appDelegate()?.handleShortcutItem(shortcutItem)
            }
            if let url = connectionOptions.urlContexts.first?.url, let rootViewController = window.rootViewController {
                _ = self?.appDelegate()?.handleOpenUrl(url: url, rootViewController: rootViewController)
            }
            if let userActivity = connectionOptions.userActivities.first {
                self?.appDelegate()?.handleContinue(userActivity)
            }
        }
    }

    private func showMainInterface(in window: UIWindow, replacing startupViewController: AppStartupViewController) {
        startupViewController.afterAppearing { [weak self] in
            let mainViewController = MainTabBarController()
            UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve) {
                UIView.performWithoutAnimation {
                    window.rootViewController = mainViewController
                    window.layoutIfNeeded()
                }
            }

            guard let self else { return }
            self.isShowingMainInterface = true
            let actions = self.mainInterfaceActions
            self.mainInterfaceActions = []
            actions.forEach { $0() }
        }
    }

    /// Runs `action` once the window shows the app, which waits for the startup sequence.
    private func whenMainInterfaceShown(_ action: @escaping () -> Void) {
        if isShowingMainInterface {
            action()
        } else {
            mainInterfaceActions.append(action)
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        appDelegate()?.handleBecomeActive()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        appDelegate()?.handleEnterBackground()
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        whenMainInterfaceShown { [weak self] in
            self?.appDelegate()?.handleContinue(userActivity)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        whenMainInterfaceShown { [weak self] in
            guard let self, let rootViewController = self.window?.rootViewController else { return }
            _ = self.appDelegate()?.handleOpenUrl(url: url, rootViewController: rootViewController)
        }
    }

    func windowScene(_ windowScene: UIWindowScene,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        whenMainInterfaceShown { [weak self] in
            self?.appDelegate()?.handleShortcutItem(shortcutItem)
        }
    }

    @objc private func themeDidChange() {
        window?.applyInterfaceStyleForActiveTheme()
    }
}
