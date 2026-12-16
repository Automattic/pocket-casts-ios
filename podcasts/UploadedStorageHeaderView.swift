import PocketCastsUtils
import SwiftUI

struct UploadedStorageHeaderView: View {
    struct Usage {
        var fileCount: Int
        var usedBytes: Int
        var limitBytes: Int

        var fractionUsed: Double {
            limitBytes > 0 ? Double(usedBytes) / Double(limitBytes) : 0
        }

        var percentageStyle: ThemeStyle {
            switch fractionUsed {
            case 0.99...: .support05
            case 0.90...: .support08
            default: .primaryText01
            }
        }
    }

    @EnvironmentObject private var theme: Theme
    let usage: Usage?
    let showUpgrade: () -> Void

    var body: some View {
        Group {
            if let usage {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        fileCount(usage)
                        Spacer(minLength: 0)
                        storageSize(usage)
                        percentage(usage)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        fileCount(usage)
                        storageSize(usage)
                        percentage(usage)
                    }
                }
                .padding(8)
                .accessibilityElement(children: .combine)
            } else {
                Button(action: showUpgrade) {
                    HStack(spacing: 8) {
                        Image(decorative: "locked-outline")
                        Text(L10n.filesNotUploaded)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(L10n.upgradeToPlus)
            }
        }
        .font(style: .caption, weight: .semibold)
        .foregroundStyle(AppTheme.color(for: .primaryText02, theme: theme))
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(AppTheme.color(for: .primaryUi02, theme: theme))
        .overlay(alignment: .bottom) { ThemedDivider() }
    }

    private func fileCount(_ usage: Usage) -> some View {
        HStack(spacing: 8) {
            Image(decorative: "cloud-gold")
            Text(usage.fileCount == 1 ? L10n.profileSingleFile : L10n.profileNumberOfFiles(usage.fileCount.localized()))
        }
    }

    private func storageSize(_ usage: Usage) -> some View {
        let used = SizeFormatter.shared.defaultFormat(bytes: Int64(usage.usedBytes))
        let limit = SizeFormatter.shared.defaultFormat(bytes: Int64(usage.limitBytes))
        return Text(verbatim: "\(used)/ \(limit)")
    }

    private func percentage(_ usage: Usage) -> some View {
        Text(L10n.profilePercentFull(usage.fractionUsed.localized(.percent)))
            .foregroundStyle(AppTheme.color(for: usage.percentageStyle, theme: theme))
    }
}

#Preview("Files storage") {
    UploadedStorageHeaderView(usage: .init(fileCount: 1, usedBytes: 900_000_000, limitBytes: 1_000_000_000), showUpgrade: {})
        .environmentObject(Theme.shared)
}
