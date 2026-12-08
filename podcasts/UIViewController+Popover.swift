import UIKit

extension UIViewController {
    /// Presents `controller` in a popover pointing at `sourceItem`. The popover stays a popover when the window narrows, instead of adapting to a sheet.
    func presentAsPopover(_ controller: UIViewController, from sourceItem: any UIPopoverPresentationControllerSourceItem, backgroundColor: UIColor?, onDismiss: (() -> Void)? = nil) {
        controller.modalPresentationStyle = .popover
        if let popover = controller.popoverPresentationController {
            let delegate = NonAdaptivePopoverDelegate(onDismiss: onDismiss)
            objc_setAssociatedObject(controller, &nonAdaptivePopoverDelegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            popover.delegate = delegate
            popover.sourceItem = sourceItem
            popover.permittedArrowDirections = [.up, .down]
            popover.backgroundColor = backgroundColor
        }
        present(controller, animated: true)
    }

    /// `sourceItem` when the window is regular width, where menus open in popovers pointing at their button.
    /// Returns nil in a compact window, where they open in bottom sheets.
    func popoverAnchor(_ sourceItem: (any UIPopoverPresentationControllerSourceItem)?) -> (any UIPopoverPresentationControllerSourceItem)? {
        guard view.window?.traitCollection.horizontalSizeClass == .regular else { return nil }
        return sourceItem
    }
}

private var nonAdaptivePopoverDelegateKey: UInt8 = 0

/// The popover holds its delegate weakly, so `presentAsPopover` retains this one with the presented controller.
private final class NonAdaptivePopoverDelegate: NSObject, UIPopoverPresentationControllerDelegate {
    private let onDismiss: (() -> Void)?

    init(onDismiss: (() -> Void)?) {
        self.onDismiss = onDismiss
    }

    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        .none
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onDismiss?()
    }
}
