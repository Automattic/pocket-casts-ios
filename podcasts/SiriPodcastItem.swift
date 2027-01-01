struct SiriPodcastItem: Codable {
    var name: String
    var uuid: String
}

extension SiriPodcastItem {
    /// Returns the item whose name best matches what the user said, or `nil` if none is close enough.
    ///
    /// The utterance can appear anywhere in a name with up to 40% of its characters wrong
    /// (inserted, deleted or substituted). Each error, and each character the match starts away
    /// from the beginning of the name, lowers the score, so exact matches near the start win.
    static func bestMatch(for utterance: String, in items: [SiriPodcastItem]) -> SiriPodcastItem? {
        let pattern = Array(utterance.lowercased())
        guard !pattern.isEmpty else { return nil }

        var best: (item: SiriPodcastItem, score: Double)?
        for item in items {
            let score = matchScore(of: pattern, in: Array(item.name.lowercased()))
            if score <= 0.4, score < best?.score ?? .infinity {
                best = (item, score)
            }
        }
        return best?.item
    }

    /// `0` is an exact match; lower is better.
    private static func matchScore(of pattern: [Character], in name: [Character]) -> Double {
        // Runs over the reversed strings, so that `edits[j]` ends up as the fewest edits that turn
        // the pattern into a substring of the name starting at `name.count - j`.
        let pattern = Array(pattern.reversed())
        let name = Array(name.reversed())
        var edits = [Int](repeating: 0, count: name.count + 1)
        for i in pattern.indices {
            var diagonal = edits[0]
            edits[0] = i + 1
            for j in name.indices {
                let substitution = diagonal + (pattern[i] == name[j] ? 0 : 1)
                diagonal = edits[j + 1]
                edits[j + 1] = min(substitution, edits[j + 1] + 1, edits[j] + 1)
            }
        }
        return edits.indices
            .map { Double(edits[$0]) / Double(pattern.count) + Double(name.count - $0) / 100 }
            .min() ?? 1
    }
}
