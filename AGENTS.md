## Building and Testing

When the `xcode` MCP server is available, prefer it for building, testing, running the app and more. Otherwise:

```bash
make build_staging
make test_staging  # PocketCastsTests only, not the module tests
make test_staging ONLY_TESTING=PocketCastsTests/YourTestClass/testMethodName
make test_staging ONLY_TESTING=PocketCastsDataModelTests  # or PocketCastsServerTests, PocketCastsUtilsTests, PocketCastsAnalyticsTests
```

## Formatting

In Claude Code, a hook (`.claude/hooks/swiftlint.sh`) autocorrects each edited Swift file and reports the violations it can't fix. Otherwise, run `make lint_changed` to lint the branch's changes, or `make format` to autocorrect. `make format` covers the whole repo, so it can also change unrelated files.

## Architecture

- `podcasts/`: the iOS app, a UIKit and SwiftUI hybrid with XIBs and storyboards, organized by feature. CarPlay lives in `podcasts/CarPlay/`.
- Other targets: `Pocket Casts Watch App/`, `Pocket Casts TV App/`, `Pocket Casts App Clip/`, `WidgetExtension/`, `Share Extension/`.
- `PocketCastsTests/`: app unit tests.
- `BuildTools/`: pins the SwiftLint and SwiftGen versions.
- `Modules/Package.swift`: a single Swift package, with targets in `Modules/Sources/` and tests in `Modules/Tests/`:
  - **PocketCastsDataModel**: GRDB persistence. All data access goes through `DataManager.shared` (`Public/DataManager.swift`).
  - **PocketCastsServer**: the API client, using Protocol Buffers.
  - **PocketCastsUtils**: shared utilities.
  - **PocketCastsAnalytics**: `Analytics`, the Tracks and logging adapters, and the A/B test provider. Add new events to `AnalyticsEvent.swift`.

## Localization

Add strings to `podcasts/en.lproj/Localizable.strings`. The build regenerates the SwiftGen `L10n` enum, used as `L10n.featureDescriptionKey(value)`.

```
/* Context for translators, including what each placeholder is */
"feature_relevantIdentifier_description" = "Value with %1$@ placeholder";
```

- Use positional specifiers (`%1$@`, `%2$@`), never string interpolation.
- Handle plurals with separate `_singular` and `_plural` keys.
- Never use `LocalizedStringKey` in SwiftUI. Use `L10n` instead.

## Code Style

For RTL support, use `.natural` text alignment and `naturalContentHorizontalAlignment` instead of `.left`/`.right`. Custom SwiftLint rules enforce this.

## Concurrency

The app is moving to Swift concurrency. New code follows these rules:

- Mark new view models, coordinators and UI helpers `@MainActor`, or use `@MainActor @Observable`.
- Mark protocols that only UI types conform to `@MainActor`.
- Don't add new `DispatchQueue.main.sync`, `NotificationCenter.postOnMainThread`, `DispatchSemaphore` or `DispatchGroup.wait` calls.
- To move work off the main thread, use `@concurrent` or nonisolated `async` functions, not `Task.detached` or `DispatchQueue.global`. The TV app turns on approachable concurrency, where a nonisolated `async` function runs on the caller's actor, so use `@concurrent` there.
- To hop to the main thread from nonisolated synchronous code, use `MainActor.runOrDispatch` (PocketCastsUtils), not `DispatchQueue.main.async`.
- Don't read UI state inside background closures. Capture the values first.
- Use `MainActor.assumeIsolated` only where UIKit guarantees the main thread. Never use it in `deinit` or in callbacks from module code.

SwiftLint warns on new `DispatchSemaphore(`, `.main.sync` and `Task.detached` calls. Each rule's `excluded` list in `.swiftlint.yml` names the files that already had them: remove a file once it no longer does.

## Themes

- In SwiftUI, use `@EnvironmentObject private var theme: Theme`, inject `.environmentObject(Theme.shared)` where the view is used, and read colors with `AppTheme.color(for: .primaryText01, theme: theme)`.
- `ThemeColor.swift` and `ThemeStyle.swift` are generated. Edit `scripts/themes/theme.csv`, then run `make generate_colors`.

## Protocol Buffers

After API changes, regenerate the server objects (the script installs `protobuf` and `swift-protobuf` with Homebrew):

```bash
make update_proto API_PATH=/path/to/pocketcasts-api/api/modules/protobuf/src/main/proto
```
