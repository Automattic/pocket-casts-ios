import Foundation
import UIKit

/// 🍞 Toast - A lightweight way to display informative overlay messages
///
/// Usage:
///
///     // Message only
///     Toast.show("Hello World!")
///
///     // Message with button
///     Toast.show("Hello", actions: [.init(title: "World", action: {
///          print("Hello World!")
///     })])
///
@MainActor
class Toast {
    private static let shared = Toast()

    /// Retain the visible window
    private var window: UIWindow? = nil
    private weak var viewModel: ToastViewModel?
    private var themeType: (any ToastTheme.Type)?
    private var bottomInsetTask: Task<Void, Never>?

    /// Display the toast message with the given title and actions
    static func show<Style: ToastTheme>(_ title: String, actions: [Action]? = nil, dismissAfter: ToastViewDismissPolicy = .interval(5.0), theme: Style = .defaultTheme) {
        // Update the visible toast in place so it doesn't animate in for the second time
        if let viewModel = shared.viewModel, shared.themeType == Style.self, Style.self != ToastIconTheme.self,
           viewModel.update(title: title, actions: actions, dismissPolicy: dismissAfter) {
            return
        }

        // Hide any active toasts
        shared.toastDismissed()

        guard let scene = SceneHelper.connectedScene() else { return }

        let viewModel = ToastViewModel(coordinator: shared, title: title, actions: actions, dismissPolicy: dismissAfter, bottomInset: bottomInset)
        let view = ToastView(viewModel: viewModel, style: theme)
        let controller = ThemedHostingController(rootView: view)

        let window = ToastWindow(windowScene: scene, viewModel: viewModel, controller: controller)
        window.makeKeyAndVisible()

        shared.window = window
        shared.viewModel = viewModel
        shared.themeType = Style.self

        shared.trackBottomInset(for: viewModel)
    }

    /// Keeps the toast above the bars when they appear, disappear or get covered while it's visible
    private func trackBottomInset(for viewModel: ToastViewModel) {
        bottomInsetTask = Task { [weak viewModel] in
            while !Task.isCancelled, let viewModel {
                let bottomInset = Self.bottomInset
                if viewModel.bottomInset != bottomInset {
                    viewModel.bottomInset = bottomInset
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// The space taken by the tab bar and the mini player at the bottom of the window
    private static var bottomInset: CGFloat {
        let rootViewController = SceneHelper.rootViewController(includeTopMost: false) as? MainTabBarController
        return rootViewController?.toastBottomInset ?? 0
    }

    /// Dismisses any visible toasts
    static func dismiss() {
        shared.bottomInsetTask?.cancel()
        shared.bottomInsetTask = nil
        shared.window?.resignKey()
        shared.window = nil
        shared.viewModel = nil
        shared.themeType = nil
    }

    struct Action: Identifiable {
        let title: String
        let action: @MainActor () -> Void

        var id: String { title }
    }
}

// MARK: - ToastCoordinator

extension Toast: ToastDelegate {
    func toastDismissed() {
        Self.dismiss()
    }
}

// MARK: - ToastWindow

/// This is a UIWindow subclass that allows passthrough events but also interaction with our SwiftUI toast view
/// The window overrides hitTest which asks the view model if the event point is within the view
private class ToastWindow: UIWindow {
    private weak var viewModel: ToastViewModel?

    init(windowScene: UIWindowScene, viewModel: ToastViewModel, controller: UIViewController) {
        self.viewModel = viewModel

        super.init(windowScene: windowScene)

        controller.view.backgroundColor = .clear
        rootViewController = controller
        windowLevel = .alert
        backgroundColor = .clear
        applyInterfaceStyleForActiveTheme()
    }

    // MARK: - Overridden

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        viewModel?.hitTest(point) ?? false ? super.hitTest(point, with: event) : nil
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
