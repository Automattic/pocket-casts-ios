import Foundation
import UIKit

extension PCSearchBarController {
    // Show and hide each run in two steps (layout, then fade, or the reverse). A quick show → hide
    // (e.g. double-tapping the Discover tab, which focuses the field and then cancels it) used to let
    // the second step of one call run after the other call had already settled, leaving the Cancel
    // button visible on top of the full-width field with `cancelButtonShowing == false`, so tapping
    // it did nothing. Each completion now checks that its call is still the latest one.

    func showCancelButton() {
        if !shouldShowCancelButton || cancelButtonShowing { return }

        cancelButtonShowing = true

        view.layoutIfNeeded()
        // Deactivate before activating: both constraints together would be unsatisfiable.
        roundedBgTrailingSpaceParent.isActive = false
        roundedBgTrailingSpaceToCancel.isActive = true

        UIView.animate(withDuration: Constants.Animation.defaultAnimationTime, animations: {
            self.view.layoutIfNeeded()
        }) { [weak self] _ in
            guard let self, self.cancelButtonShowing else { return }

            UIView.animate(withDuration: Constants.Animation.defaultAnimationTime / 2) {
                self.cancelButton.alpha = 1
            }
        }
    }

    func hideCancelButton() {
        if !shouldShowCancelButton || !cancelButtonShowing { return }

        cancelButtonShowing = false

        view.layoutIfNeeded()
        UIView.animate(withDuration: Constants.Animation.defaultAnimationTime / 2, animations: {
            self.cancelButton.alpha = 0
        }) { [weak self] _ in
            guard let self, !self.cancelButtonShowing else { return }

            self.roundedBgTrailingSpaceToCancel.isActive = false
            self.roundedBgTrailingSpaceParent.isActive = true
            UIView.animate(withDuration: Constants.Animation.defaultAnimationTime) {
                self.view.layoutIfNeeded()
            }
        }
    }
}
