import SwiftUI
import PocketCastsUtils

struct UpNextEntryView: View {
    @EnvironmentObject var theme: Theme
    @ObservedObject var model = UpNextHistoryModel()
    @Environment(\.dismiss) var dismiss

    @State var showingAlert = false

    let entryDate: Date

    init(entryDate: Date) {
        self.entryDate = entryDate
    }

    var body: some View {
        if LiquidGlass.isEnabled, #available(iOS 26.0, *) {
            liquidGlassBody
        } else {
            legacyBody
        }
    }

    @available(iOS 26.0, *)
    private var liquidGlassBody: some View {
        NavigationStack {
            episodeList
                .navigationTitle("\(entryDate.formatted())")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) {
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.restore) {
                            showingAlert = true
                        }
                    }
                }
                .restoreAlert(isPresented: $showingAlert, onRestore: restore)
        }
        .applyDefaultThemeOptions()
    }

    private var legacyBody: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                Button(L10n.restore) {
                    showingAlert = true
                }
                .restoreAlert(isPresented: $showingAlert, onRestore: restore)
                Spacer()
                Text("\(entryDate.formatted())").bold()
                Spacer()
                Button(L10n.cancel) {
                    dismiss()
                }
            }.padding()

            episodeList
        }
        .navigationTitle("\(entryDate.formatted())")
        .background(theme.primaryUi04)
        .applyDefaultThemeOptions()
    }

    private var episodeList: some View {
        List(model.episodes, id: \.uuid) { episode in
            UpNextHistoryEpisodeRow(episode: episode)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(theme.primaryUi02)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .onAppear { model.loadEpisodes(for: entryDate) }
    }

    private func restore() {
        model.reAddMissingItems(entry: entryDate)
        dismiss()
    }
}

private extension View {
    func restoreAlert(isPresented: Binding<Bool>, onRestore: @escaping () -> Void) -> some View {
        alert(L10n.restoreUpNext, isPresented: isPresented, actions: {
            Button(L10n.restore, action: onRestore)
            Button(L10n.cancel, role: .cancel) { }
        }, message: {
            Text(L10n.restoreUpNextMessage)
        })
    }
}

#Preview {
    UpNextEntryView(entryDate: Date())
}
