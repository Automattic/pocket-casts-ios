import PocketCastsUtils
import SwiftUI
import UIKit

/// Covers the app while `AppStartup` runs. It starts out looking like the launch screen, explains
/// what's going on once the startup takes longer than `AppStartupView.progressDelay`, and shows
/// what went wrong if it fails.
final class AppStartupViewController: UIHostingController<AppStartupView> {
    private var hasAppeared = false
    private var appearActions: [() -> Void] = []

    init() {
        super.init(rootView: AppStartupView(startup: .shared, contactSupport: {}))
        rootView = AppStartupView(startup: .shared, contactSupport: { [weak self] in
            self?.contactSupport()
        })
        // Matches the launch screen, which is always dark.
        overrideUserInterfaceStyle = .dark
    }

    @MainActor dynamic required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        hasAppeared = true
        let actions = appearActions
        appearActions = []
        actions.forEach { $0() }
    }

    /// Runs `action` once the screen has appeared, so that replacing it doesn't cut its appearance transition short.
    func afterAppearing(_ action: @escaping () -> Void) {
        if hasAppeared {
            action()
        } else {
            appearActions.append(action)
        }
    }

    private func contactSupport() {
        EmailHelper().presentSupportDialog(self, type: .startupFailure)
    }
}

struct AppStartupView: View {
    /// How long the startup runs before the screen explains what's going on.
    static let progressDelay = Duration.seconds(1.5)

    @ObservedObject var startup: AppStartup
    let contactSupport: () -> Void

    @State private var showsProgress = false
    /// The failure that stays on screen while the startup runs again.
    @State private var retriedFailure: AppStartupFailure?

    var body: some View {
        ZStack {
            Color.launchScreenBackground
                .ignoresSafeArea()

            if let failure = displayedFailure {
                AppStartupFailureView(
                    failure: failure,
                    isRetrying: retriedFailure != nil,
                    retry: { retry(after: failure) },
                    continueAnyway: { startup.continueAfterFailure() },
                    contactSupport: contactSupport
                )
                .transition(.opacity)
            } else {
                progress
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .animation(.easeInOut(duration: 0.4), value: showsProgress)
        .animation(.easeInOut(duration: 0.3), value: displayedFailure != nil)
        .task {
            try? await Task.sleep(for: Self.progressDelay)
            showsProgress = true
        }
        .onChange(of: displayedFailure != nil) {
            showsProgress = true
        }
    }

    private var displayedFailure: AppStartupFailure? {
        switch startup.state {
        case .failed(let failure): failure
        case .running(.openDatabase): retriedFailure
        case .notStarted, .running, .ready: nil
        }
    }

    /// Keeps the error on screen with a spinner in its button while the startup runs again, for long
    /// enough to see even when it fails right away.
    private func retry(after failure: AppStartupFailure) {
        retriedFailure = failure
        Task {
            async let minimumDuration: Void? = try? await Task.sleep(for: .milliseconds(600))
            await startup.retry()
            _ = await minimumDuration
            retriedFailure = nil
        }
    }

    /// The logo where the launch screen has it, with the progress fading in under it.
    private var progress: some View {
        VStack(spacing: 32) {
            Image("splashlogo")
                .resizable()
                .frame(width: 89, height: 89)
                .opacity(showsProgress ? 1 : 0.1)
                .accessibilityHidden(true)

            if showsProgress {
                VStack(spacing: 12) {
                    Text(L10n.appStartupProgressTitle)
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(L10n.appStartupProgressMessage)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(.white)
                        Text(stepDescription)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.7))
                            .contentTransition(.opacity)
                    }
                    .padding(.top, 20)
                    .accessibilityElement(children: .combine)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
                .padding(.horizontal, 32)
                .transition(.opacity.combined(with: .offset(y: 12)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The launch screen centers the logo in the whole screen, not the safe area.
        .ignoresSafeArea()
    }

    private var stepDescription: String {
        guard case .running(let step) = startup.state else {
            return L10n.appStartupStepOpenDatabase
        }
        return switch step {
        case .openDatabase: L10n.appStartupStepOpenDatabase
        case .cleanUpDatabase: L10n.appStartupStepCleanUpDatabase
        case .optimizeDatabase: L10n.appStartupStepOptimizeDatabase
        }
    }
}

private struct AppStartupFailureView: View {
    let failure: AppStartupFailure
    let isRetrying: Bool
    let retry: () -> Void
    let continueAnyway: () -> Void
    let contactSupport: () -> Void

    @State private var copiedDetails = false
    @ScaledMetric(relativeTo: .footnote) private var copyIconSize = 16.0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.pocketCastsRed)
                    .padding(.bottom, 8)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                details
                    .padding(.top, 8)
            }
            .frame(maxWidth: 480)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            buttons
                .frame(maxWidth: 480)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                .background(Color.launchScreenBackground)
        }
    }

    private var title: String {
        switch failure.error {
        case .databaseUnavailable: L10n.appStartupFailedTitle
        case .migrationFailed: L10n.appStartupMigrationFailedTitle
        }
    }

    private var message: String {
        switch failure.error {
        case .databaseUnavailable: L10n.appStartupFailedMessage
        case .migrationFailed: L10n.appStartupMigrationFailedMessage
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.appStartupDetails)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button {
                    UIPasteboard.general.string = failure.details
                    copiedDetails = true
                } label: {
                    Label {
                        Text(L10n.copy)
                    } icon: {
                        Image(systemName: copiedDetails ? "checkmark" : "doc.on.doc")
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: copyIconSize, height: copyIconSize)
                            .accessibilityHidden(true)
                    }
                    .font(.footnote.weight(.semibold))
                }
                .tint(.white)
                .task(id: copiedDetails) {
                    guard copiedDetails else { return }
                    try? await Task.sleep(for: .seconds(2))
                    copiedDetails = false
                }
            }
            Text(failure.details)
                .font(.footnote.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            switch failure.error {
            case .databaseUnavailable:
                Button(action: retry) {
                    if isRetrying {
                        ProgressView()
                            .tint(.white)
                            .accessibilityLabel(L10n.tryAgain)
                    } else {
                        Text(L10n.tryAgain)
                    }
                }
                .buttonStyle(AppStartupButtonStyle(isPrimary: true))
                .disabled(isRetrying)
            case .migrationFailed:
                Button(L10n.appStartupContinueAnyway, action: continueAnyway)
                    .buttonStyle(AppStartupButtonStyle(isPrimary: true))
            }
            Button(L10n.appStartupContactSupport, action: contactSupport)
                .buttonStyle(AppStartupButtonStyle(isPrimary: false))
        }
    }
}

private struct AppStartupButtonStyle: ButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background(isPrimary ? Color.pocketCastsRed : .white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private extension Color {
    /// The background of `Launch Screen.xib`.
    static let launchScreenBackground = Color(.sRGB, red: 30 / 255, green: 31 / 255, blue: 30 / 255)
    static let pocketCastsRed = Color(hex: "F43E37")
}
