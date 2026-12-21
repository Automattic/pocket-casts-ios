import Foundation

@MainActor
protocol ToastDelegate: AnyObject {
    /// Called after the toast has been visibly dismissed.
    func toastDismissed()
}

enum ToastViewDismissPolicy {
    case never
    case interval(TimeInterval)
}

@MainActor
class ToastViewModel: ObservableObject {
    weak var coordinator: ToastDelegate?

    private var frame: CGRect? = nil
    private var autoDismissTask: Task<Void, Never>?

    let title: String
    let actions: [Toast.Action]
    let dismissPolicy: ToastViewDismissPolicy
    let aboveMiniPlayer: Bool
    /// Distance from the bottom of the window that the toast should stay clear of
    let bottomInset: CGFloat

    deinit {
        autoDismissTask?.cancel()
    }

    /// When this is true the view should animate out and call `didDismiss`
    @Published var didAutoDismiss = false

    init(coordinator: ToastDelegate, title: String, actions: [Toast.Action]?, dismissPolicy: ToastViewDismissPolicy, aboveMiniPlayer: Bool = false, bottomInset: CGFloat = 0) {
        self.coordinator = coordinator
        self.title = title
        self.actions = actions ?? []
        self.dismissPolicy = dismissPolicy
        self.aboveMiniPlayer = aboveMiniPlayer
        self.bottomInset = bottomInset
    }

    // MARK: - Window Methods

    // Inform the window whether the touch point is within the toast view or not
    func hitTest(_ point: CGPoint) -> Bool {
        frame?.contains(point) ?? false
    }

    // MARK: - View Methods

    /// Update the content frame
    func updateFrame(_ frame: CGRect) {
        self.frame = frame
    }

    func didAppear() {
        // Start the auto dismiss timer
        switch dismissPolicy {
        case .never:
            return
        case .interval(let dismissTime):
            autoDismissTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(dismissTime))
                guard !Task.isCancelled else { return }
                self?.handleAutoDismiss()
            }
        }
    }

    // If the toast is already being dismiss, then cancel the timer
    func willDismiss() {
        autoDismissTask?.cancel()
        autoDismissTask = nil

        // Reset the frame to prevent the hit testing from triggering on an invisible view
        frame = nil
    }

    // Once the toast is fully dismissed, inform the coordinator to do cleanup
    func didDismiss() {
        coordinator?.toastDismissed()
    }

    private func handleAutoDismiss() {
        // Reset timer/frame
        willDismiss()

        // Inform the view we're dismissing now
        didAutoDismiss = true
    }
}
