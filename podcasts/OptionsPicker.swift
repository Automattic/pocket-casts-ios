import UIKit

class OptionsPicker {
    private var title: String?
    private var description: String?
    private var optionsController: OptionsPickerRootController?

    private var noActionCallback: (() -> Void)?

    init(title: String? = nil, description: String? = nil, themeOverride: Theme.ThemeType? = nil, iconTintStyle: ThemeStyle = .primaryIcon01, colors: OptionsPickerRootController.Colors? = nil) {
        self.title = title
        self.description = description
        setup(themeOverride: themeOverride, iconTintStyle: iconTintStyle, colors: colors)
    }

    private func setup(themeOverride: Theme.ThemeType?, iconTintStyle: ThemeStyle = .primaryIcon01, colors: OptionsPickerRootController.Colors? = nil) {
        optionsController = OptionsPickerRootController()
        optionsController?.delegate = self
        optionsController?.setup(title: title, description: description, themeOverride: themeOverride, iconTintStyle: iconTintStyle, colors: colors)
    }

    func addAction(action: OptionAction) {
        optionsController?.addAction(action: action)
    }

    func addActions(_ actions: [OptionAction]) {
        for action in actions {
            addAction(action: action)
        }
    }

    func addSegmentedAction(name: String, icon: String?, actions: [OptionAction]) {
        optionsController?.addSegmentedAction(name: name, icon: icon, actions: actions)
    }

    func addDescriptiveActions(title: String, message: String?, icon: String, actions: [OptionAction]) {
        optionsController?.addDescriptiveActions(title: title, message: message, icon: icon, actions: actions)
    }

    func addAttributedDescriptiveActions(title: String, message: String, icon: String, actions: [OptionAction]) {
        optionsController?.addAttributedDescriptiveActions(title: title, message: message, icon: icon, actions: actions)
    }

    func setNoActionCallback(_ callback: @escaping () -> Void) {
        noActionCallback = callback
    }

    /// Presents the options using a native, self-sizing sheet from the given
    /// view controller. The sheet's height is adjusted to fit the available
    /// options, capped at the screen height.
    /// - Parameter popoverAnchor: When set, the options are shown in a popover pointing at this item instead.
    func present(from presentingViewController: UIViewController, popoverAnchor: (any UIPopoverPresentationControllerSourceItem)? = nil) {
        guard let optionsController else { return }
        if let popoverAnchor {
            optionsController.configureForPopoverPresentation()
            presentingViewController.presentAsPopover(optionsController, from: popoverAnchor, backgroundColor: optionsController.popoverBackgroundColor, onDismiss: { [weak self] in
                self?.controllerDidAnimateOut(optionChosen: false)
            })
            return
        }
        optionsController.modalPresentationStyle = .formSheet
        if let sheet = optionsController.sheetPresentationController {
            optionsController.configureForSheetPresentation()
            sheet.delegate = optionsController
            sheet.detents = [.custom { [weak optionsController] context in
                optionsController?.preferredSheetHeight(limitedTo: context.maximumDetentValue, traitCollection: context.containerTraitCollection) ?? context.maximumDetentValue
            }]
        }
        presentingViewController.present(optionsController, animated: true)
    }

    /// Presents the options as a native sheet from the app's top-most view
    /// controller. Use this when there's no obvious presenting controller at
    /// the call site.
    /// - Parameter popoverAnchor: When set, the options are shown in a popover pointing at this item instead.
    @MainActor
    func present(popoverAnchor: (any UIPopoverPresentationControllerSourceItem)? = nil) {
        #if !APPCLIP
        guard let presenter = SceneHelper.rootViewController() else {
            // This should never happen
            assertionFailure("Unable to find a view controller to present the options picker from")
            return
        }
        present(from: presenter, popoverAnchor: popoverAnchor)
        #endif
    }

    func controllerDidAnimateOut(optionChosen: Bool) {
        if let noActionCallback, !optionChosen {
            noActionCallback()
        }

        optionsController?.delegate = nil
    }
}
