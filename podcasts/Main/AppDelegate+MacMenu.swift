#if targetEnvironment(macCatalyst)
import UIKit

extension AppDelegate {
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        MainTabBarController.buildMacMenus(with: builder)
    }
}
#endif
