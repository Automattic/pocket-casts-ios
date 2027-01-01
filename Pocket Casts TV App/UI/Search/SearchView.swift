import SwiftUI

struct SearchView<ViewModel: SearchableViewModel>: View {

    @Environment(MainTabViewModel.self) var tabRouter: MainTabViewModel

    @Bindable var model: ViewModel
    @State private var searchText = ""

    @State private var path = StackPath()

    var body: some View {
        NavigationStack(path: $path.navigationPath) {
            VStack {
                SearchResultsView(model: model)
            }
            .searchable(text: $searchText, prompt: L10n.tvSearchPrompt)
            // Keep these as plain `Text`. Wrapping a suggestion in a `Button` sends tvOS
            // into an endless focus loop, freezing the app when the suggestion gets focus.
            .searchSuggestions {
                ForEach(suggestions, id: \.self) { suggestion in
                    Text(suggestion)
                        .searchCompletion(suggestion)
                }
            }
            .searchScopes($model.scope) {
                if model.isInSearchMode {
                    ForEach(model.availableScopes, id: \.self) { scope in
                        Text(" \(scope.localizedName) ")
                            .tag(scope)
                    }
                }
            }
            .onSubmit {
                model.saveHistory(searchText)
            }
            .onChange(of: searchText) { oldValue, newValue in
                trackSuggestionTapped(oldValue: oldValue, newValue: newValue)
                model.search(query: newValue)
            }
            .onChange(of: model.scope) { _, newValue in
                Analytics.track(.searchFilterTapped, properties: ["source": "search", "filter": newValue.analyticsDescription])
            }
            .onAppear {
                Analytics.track(.searchShown, properties: ["source": "search"])
            }
        }
        .syncNavigationDetail(path: path.navigationPath, tabRouter: tabRouter)
        .environment(path)
    }

    private var suggestions: [String] {
        model.isInSearchMode ? model.autoCompleteSuggestions : model.searchHistory
    }

    /// Plain suggestions have no tap action, so a tap is inferred from the search text
    /// becoming one of them in a single change. Edits of one character are ignored, as
    /// those come from the keyboard.
    private func trackSuggestionTapped(oldValue: String, newValue: String) {
        guard abs(newValue.count - oldValue.count) > 1, suggestions.contains(newValue) else {
            return
        }
        if model.isInSearchMode {
            Analytics.track(.searchPredictiveTermTapped, properties: ["term": newValue, "source": "search"])
        } else {
            Analytics.track(.searchHistoryItemTapped, properties: ["type": "search_term", "source": "search"])
        }
    }
}

#Preview {
    SearchView(model: SearchViewModel())
        .environment(MainTabViewModel())
}
