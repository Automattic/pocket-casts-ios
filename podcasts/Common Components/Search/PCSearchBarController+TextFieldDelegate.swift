import Foundation
import UIKit

extension PCSearchBarController: UITextFieldDelegate {
    func textFieldDidBeginEditing(_ textField: UITextField) {
        NotificationCenter.default.post(name: Constants.Notifications.textEditingDidStart, object: nil)
        showCancelButton()
        searchDelegate?.searchDidBegin()
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        NotificationCenter.default.post(name: Constants.Notifications.textEditingDidEnd, object: nil)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if let searchTerm = textField.text, !searchTerm.isEmpty {
            textField.resignFirstResponder()
            cancelSearchTimer()
            search(searchTerm: searchTerm, triggerdByTimer: false)
        }

        return true
    }

    @objc func textFieldDidChange() {
        let searchTerm = searchTextField.text

        if let searchTerm, !searchTerm.isEmpty {
            clearSearchBtn.isHidden = false
            searchDelegate?.searchTermChanged(searchTerm)
            resetSearchTimer()
        } else {
            clearSearchBtn.isHidden = true
            cancelSearchTimer()
            searchDelegate?.searchWasCleared()
        }
    }
}
