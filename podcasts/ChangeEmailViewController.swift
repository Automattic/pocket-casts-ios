import PocketCastsServer
import UIKit

@MainActor
protocol ChangeEmailDelegate: AnyObject {
    func emailChanged()
}

class ChangeEmailViewController: PCViewController, UITextFieldDelegate {
    weak var delegate: ChangeEmailDelegate?

    @IBOutlet var scrollView: UIScrollView!

    @IBOutlet var stackView: UIStackView!

    @IBOutlet var contentView: ThemeableView! {
        didSet {
            contentView.style = .primaryUi02
        }
    }

    @IBOutlet var emailLabelSizeConstraint: NSLayoutConstraint!

    @IBOutlet var currentEmailLabel: ThemeableLabel! {
        didSet {
            currentEmailLabel.text = L10n.currentEmailPrompt
            currentEmailLabel.font = .font(ofSize: 15, weight: .medium, scalingWith: .subheadline)
        }
    }

    @IBOutlet var emailInfoLabel: ThemeableLabel! {
        didSet {
            emailInfoLabel.style = .primaryText02
            emailInfoLabel.text = L10n.currentEmailPrompt.localizedCapitalized
            emailInfoLabel.font = .font(ofSize: 14, weight: .medium, scalingWith: .footnote)
        }
    }

    @IBOutlet var emailField: ThemeableTextField! {
        didSet {
            emailField.placeholder = L10n.newEmailAddressPrompt
            emailField.delegate = self
            emailField.addTarget(self, action: #selector(emailFieldDidChange), for: UIControl.Event.editingChanged)
        }
    }

    @IBOutlet var passwordField: ThemeableTextField! {
        didSet {
            passwordField.placeholder = L10n.signInPasswordPrompt
            passwordField.delegate = self
            passwordField.addTarget(self, action: #selector(passwordFieldDidChange), for: UIControl.Event.editingChanged)
        }
    }

    @IBOutlet var mainButton: ThemeableRoundedButton! {
        didSet {
            mainButton.isEnabled = false
            mainButton.buttonStyle = .primaryInteractive01Disabled
            mainButton.textStyle = .primaryInteractive02
            mainButton.setTitle(L10n.confirm, for: .normal)
            mainButton.titleLabel?.adjustsFontForContentSizeCategory = true
            mainButton.titleLabel?.font = .font(ofSize: 17, weight: .semibold, scalingWith: .body)
        }
    }

    @IBOutlet var emailBorderView: ThemeableSelectionView! {
        didSet {
            emailBorderView.style = .primaryField02
            emailBorderView.isSelected = true
        }
    }

    @IBOutlet var passwordBorderView: ThemeableSelectionView! {
        didSet {
            passwordBorderView.style = .primaryField02
            passwordBorderView.isSelected = false
        }
    }

    @IBOutlet var keyImage: UIImageView! {
        didSet {
            keyImage.tintColor = AppTheme.colorForStyle(.primaryField03Active)
        }
    }

    @IBOutlet var mailImage: UIImageView! {
        didSet {
            mailImage.tintColor = AppTheme.colorForStyle(.primaryField03Active)
        }
    }

    @IBOutlet var errorView: UIView!
    @IBOutlet var errorLabel: ThemeableLabel! {
        didSet {
            errorLabel.style = .support05
            errorLabel.font = .font(ofSize: 15, weight: .regular, scalingWith: .largeTitle)
        }
    }

    @IBOutlet var statusImage: UIImageView! {
        didSet {
            statusImage.tintColor = AppTheme.colorForStyle(.support02)
        }
    }

    @IBOutlet var showPasswordBtn: UIButton! {
        didSet {
            showPasswordBtn.tintColor = ThemeColor.primaryIcon03()
        }
    }

    @IBOutlet var activityIndicatorView: UIActivityIndicatorView! {
        didSet {
            activityIndicatorView.isHidden = true
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L10n.changeEmail
        scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor).isActive = true

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: ChangeEmailViewController, _) in
            controller.updateSize()
        }

        currentEmailLabel.text = ServerSettings.syncingEmail()
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(backTapped))
        navigationController?.navigationBar.setValue(true, forKey: "hidesShadow")

        updateButtonState()
        updateShowPasswordButton()
        updateSize()
    }

    deinit {
        emailField?.removeTarget(self, action: #selector(emailFieldDidChange), for: UIControl.Event.editingChanged)
        emailField?.delegate = nil
        passwordField?.removeTarget(self, action: #selector(passwordFieldDidChange), for: .editingChanged)
        passwordField?.delegate = nil
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        emailField.becomeFirstResponder()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        emailField.resignFirstResponder()
        passwordField.resignFirstResponder()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        AppTheme.defaultStatusBarStyle()
    }

    override func handleThemeChanged() {
        showPasswordBtn.tintColor = AppTheme.colorForStyle(.primaryIcon03)
        mailImage.tintColor = AppTheme.colorForStyle(.primaryField03Active)
        keyImage.tintColor = AppTheme.colorForStyle(.primaryField03Active)
        statusImage.tintColor = AppTheme.colorForStyle(.support02)
    }

    // MARK: - Actions

    @objc func backTapped() {
        dismiss(animated: true, completion: nil)
    }

    @IBAction func toggleHidePassword(_ sender: Any) {
        passwordField.isSecureTextEntry.toggle()
        updateShowPasswordButton()
    }

    @IBAction func changeTapped(_ sender: Any) {
        passwordField.resignFirstResponder()
        emailField.resignFirstResponder()
        changePassword()
    }

    @objc func changePassword() {
        guard let newEmail = emailField.text, let password = passwordField.text else {
            errorView.isHidden = false
            return
        }

        activityIndicatorView.isHidden = false
        activityIndicatorView.startAnimating()
        mainButton.setTitle("", for: .normal)
        contentView.alpha = 0.3
        ApiServerHandler.shared.changeEmailRequest(newEmail: newEmail, password: password, completion: { success in
            DispatchQueue.main.async {
                self.activityIndicatorView.stopAnimating()
            }
            if success {
                Analytics.track(.userEmailUpdated)

                ServerSettings.setSyncingEmail(email: newEmail)
                self.delegate?.emailChanged()
                Settings.setLoginDetailsUpdated()
                DispatchQueue.main.async {
                    let updatedVC = AccountUpdatedViewController()
                    updatedVC.titleText = L10n.changeEmailConf
                    updatedVC.detailText = L10n.funnyConfMsg
                    updatedVC.imageName = AppTheme.changedEmailImageName
                    self.navigationController?.pushViewController(updatedVC, animated: true)
                }
            } else {
                DispatchQueue.main.async {
                    self.mainButton.setTitle(L10n.confirm, for: .normal)
                    self.errorView.isHidden = false
                    self.contentView.alpha = 1
                }
            }
        })
    }

    // MARK: - UITextField Methods

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField == emailField {
            passwordField.becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
        }
        return true
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        NotificationCenter.default.post(name: Constants.Notifications.textEditingDidStart, object: nil)
        if textField == emailField {
            emailBorderView.isSelected = true
            passwordBorderView.isSelected = false
        } else {
            emailBorderView.isSelected = false
            passwordBorderView.isSelected = true
        }
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        NotificationCenter.default.post(name: Constants.Notifications.textEditingDidEnd, object: nil)
    }

    // MARK: - Private helpers

    @objc func emailFieldDidChange() {
        updateButtonState()
    }

    @objc func passwordFieldDidChange() {
        updateButtonState()
        hideErrorMessage()
    }

    private func updateButtonState() {
        mainButton.isEnabled = validFields()
        statusImage.isHidden = !validFields()
        mainButton.buttonStyle = mainButton.isEnabled ? .primaryInteractive01 : .primaryInteractive01Disabled
        isModalInPresentation = emailField.hasText || passwordField.hasText
    }

    private func updateShowPasswordButton() {
        if passwordField.isSecureTextEntry {
            showPasswordBtn.setImage(UIImage(named: "eye-crossed"), for: .normal)
            showPasswordBtn.accessibilityLabel = L10n.signInHidePasswordLabel
        } else {
            showPasswordBtn.setImage(UIImage(named: "eye"), for: .normal)
            showPasswordBtn.accessibilityLabel = L10n.signInShowPasswordLabel
        }
    }

    private func validFields() -> Bool {
        if let email = emailField.text, email.contains("@") {
            let emailRegEx = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
            let emailTest = NSPredicate(format: "SELF MATCHES %@", emailRegEx)
            return emailTest.evaluate(with: email)
        }

        return false
    }

    private func hideErrorMessage() {
        if errorView.isHidden { return }

        errorView.isHidden = true
    }

    // MARK: - Orientation

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        .portrait
    }

    // MARK: - Dynamic Type Support

    private func updateSize() {
        let largeSize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        stackView.axis = largeSize ? .vertical : .horizontal
        stackView.alignment = largeSize ? .leading : .fill
        currentEmailLabel.textAlignment = largeSize ? .natural : .right
        emailLabelSizeConstraint.isActive = largeSize ? false : true
    }
}
