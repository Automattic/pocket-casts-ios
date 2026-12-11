import PocketCastsDataModel
import PocketCastsServer
import UIKit

/// The first lines of episodes' show notes, which Paper runs under headlines. The library doesn't keep
/// them for most episodes, so they're fetched a show at a time.
@MainActor
final class PaperStandfirsts {
    static let shared = PaperStandfirsts()

    private let retriever = ShowInfoDataRetriever()
    private var shows = [String: Task<[String: String], Never>]()
    private var loaded = [String: String]()

    /// The standfirst if it's already at hand
    func standfirst(for episode: Episode) -> String? {
        loaded[episode.uuid] ?? episode.episodeDescription.flatMap(Self.standfirst(fromHTML:))
    }

    func loadStandfirst(episodeUuid: String, podcastUuid: String) async -> String? {
        let show = shows[podcastUuid] ?? Task { [retriever] in
            guard let data = try? await retriever.loadShowInfoData(for: podcastUuid) else { return [:] }

            return await Task.detached { Self.standfirsts(in: data) }.value
        }
        shows[podcastUuid] = show

        let standfirsts = await show.value
        // Nothing came back, so the next ask tries again
        if standfirsts.isEmpty, shows[podcastUuid] == show {
            shows[podcastUuid] = nil
        }
        loaded.merge(standfirsts) { _, new in new }
        return loaded[episodeUuid]
    }

    nonisolated private static func standfirsts(in data: Data) -> [String: String] {
        struct Response: Decodable {
            struct Show: Decodable { let episodes: [Notes] }
            struct Notes: Decodable {
                let uuid: String
                let show_notes: String?
            }

            let podcast: Show
        }

        let episodes = (try? JSONDecoder().decode(Response.self, from: data))?.podcast.episodes ?? []
        return Dictionary(episodes.compactMap { notes in
            notes.show_notes.flatMap(standfirst(fromHTML:)).map { (notes.uuid, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    /// The start of the show notes as plain text
    nonisolated private static func standfirst(fromHTML html: String) -> String? {
        var text = String(html.prefix(1500))
            // Block elements separate words, inline ones don't
            .replacingOccurrences(of: "(?i)</?(p|br|div|li|ul|ol|h[1-6])\\b[^>]*>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]*>?", with: "", options: .regularExpression)
        text = text.applyingTransform(StringTransform("Any-Hex/XML10"), reverse: true) ?? text
        text = text.applyingTransform(StringTransform("Any-Hex/XML"), reverse: true) ?? text
        for (entity, character) in [("&rsquo;", "’"), ("&lsquo;", "‘"), ("&rdquo;", "”"), ("&ldquo;", "“"), ("&mdash;", "—"), ("&ndash;", "–"), ("&hellip;", "…")] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        text = HTMLEntititiesFilter().filter(text)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : String(text.prefix(300))
    }
}
