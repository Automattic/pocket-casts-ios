import GRDB
import SQLite3
import XCTest
@testable import PocketCastsDataModel

/// Measures the queries behind smart playlists: the episode list, the artwork on the Playlists tab and the count.
///
/// The main metric is the number of database pages SQLite reads with an empty page cache, which doesn't depend on
/// the machine. Each test checks that `findPlaylistEpisodes(limit:query:)` returns the same episodes as SQLite's own
/// plan, reads no more than a table scan plus its bounded walk, and reads no more than SQLite's own plan when that
/// plan costs less than half a scan. It prints the pages and times of every query.
///
/// To measure a real library, pass the path of a `podcast_newDB.sqlite3` (the test works on a copy):
/// `TEST_RUNNER_PLAYLIST_PERFORMANCE_DATABASE=<path> make test_staging ONLY_TESTING=PocketCastsDataModelTests/PlaylistQueryPerformanceTests`
final class PlaylistQueryPerformanceTests: XCTestCase {
    /// The unarchived episodes are all recent, and a quarter of the podcasts are unfollowed.
    func testMostlyArchivedLibrary() throws {
        let library = try Library.generate(episodes: 200_000, archivedShare: 0.97)
        try measure(library, cases: Self.rules(podcastUuids: library.followedPodcastUuids))
    }

    func testUnarchivedLibrary() throws {
        let library = try Library.generate(episodes: 200_000, archivedShare: 0)
        try measure(library, cases: Self.rules(podcastUuids: library.followedPodcastUuids))
    }

    func testDatabaseFromEnvironment() throws {
        guard let path = ProcessInfo.processInfo.environment["PLAYLIST_PERFORMANCE_DATABASE"] else {
            throw XCTSkip("Set PLAYLIST_PERFORMANCE_DATABASE to the path of a database to measure it")
        }
        let library = try Library.copy(of: path)
        let saved = library.dataManager.allPlaylists(includeDeleted: false).filter { !$0.manual }.map {
            ($0, [PlaylistSort(rawValue: $0.sortType) ?? .newestToOldest])
        }
        try measure(library, cases: saved + Self.rules(podcastUuids: library.followedPodcastUuids))
    }

    // MARK: - Measuring

    private func measure(_ library: Library, cases: [(EpisodeFilter, [PlaylistSort])]) throws {
        let original = DataManager.shared
        DataManager.shared = library.dataManager
        defer { DataManager.shared = original }

        var report = [
            library.summary,
            "| Playlist | Sort | Episodes | List: SQLite's plan | List: scan | List | Artwork: SQLite's plan | Artwork | Count |",
            "|---|---|---|---|---|---|---|---|---|"
        ]
        for (playlist, sorts) in cases {
            for sort in sorts {
                func query(_ clause: PlaylistQueryBuilder.SelectClause, limit: Int) -> (PlaylistQueryBuilder.DateOrder) -> String {
                    { PlaylistQueryBuilder.query(clause: clause, for: playlist, limit: limit, shouldShowArchived: false, sortType: sort, dateOrder: $0) }
                }
                let list = query(.episode, limit: 1000)
                let artwork = query(.firstDistinctEpisodes, limit: 4)
                let count = PlaylistQueryBuilder.query(clause: .allEpisodeCount, for: playlist, shouldShowArchived: false)
                let dataManager = library.dataManager

                var expected: [Episode] = []
                var loaded: [Episode] = []
                let listPlan = try library.cost { expected = dataManager.findPlaylistEpisodesWhere(query: list(.automatic), arguments: nil) }
                let listScan = try library.cost { _ = dataManager.findPlaylistEpisodesWhere(query: list(.scan), arguments: nil) }
                let listCost = try library.cost { loaded = dataManager.findPlaylistEpisodes(limit: 1000, query: list) }
                let artworkPlan = try library.cost { _ = dataManager.findPlaylistEpisodesWhere(query: artwork(.automatic), arguments: nil) }
                let artworkScan = try library.cost { _ = dataManager.findPlaylistEpisodesWhere(query: artwork(.scan), arguments: nil) }
                let artworkCost = try library.cost { _ = dataManager.findPlaylistEpisodes(limit: 4, query: artwork) }
                let countCost = try library.cost { _ = try library.pool.read { db in try Int.fetchOne(db, sql: count) } }

                let name = "\(playlist.playlistName), \(sort.name)"
                XCTAssertEqual(loaded.map(\.uuid).sorted(), expected.map(\.uuid).sorted(), name)
                assertCost(listCost, plan: listPlan, scan: listScan, walkBudget: library.walkBudget(limit: 1000), "List: \(name)")
                assertCost(artworkCost, plan: artworkPlan, scan: artworkScan, walkBudget: library.walkBudget(limit: 4), "Artwork: \(name)")

                report.append("| \(playlist.playlistName) | \(sort.name) | \(expected.count) | \(listPlan) | \(listScan) | \(listCost) | \(artworkPlan) | \(artworkCost) | \(countCost) |")
            }
        }
        print(report.joined(separator: "\n"))
    }

    private func assertCost(_ cost: QueryCost, plan: QueryCost, scan: QueryCost, walkBudget: Int, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let slack = walkBudget / 4 + 100
        XCTAssertLessThanOrEqual(cost.pages, scan.pages + walkBudget + slack, message, file: file, line: line)
        if plan.pages < scan.pages / 2 {
            XCTAssertLessThanOrEqual(cost.pages, plan.pages + plan.pages / 4 + 100, message, file: file, line: line)
        }
    }

    /// Smart playlists with each kind of rule, sorted newest and oldest first.
    private static func rules(podcastUuids: [String]) -> [(EpisodeFilter, [PlaylistSort])] {
        func playlist(_ name: String, configure: (EpisodeFilter) -> Void) -> (EpisodeFilter, [PlaylistSort]) {
            let playlist = EpisodeFilter()
            playlist.uuid = UUID().uuidString
            playlist.playlistName = name
            playlist.filterAllPodcasts = true
            playlist.filterDownloaded = true
            playlist.filterNotDownloaded = true
            configure(playlist)
            return (playlist, [.newestToOldest, .oldestToNewest])
        }
        return [
            playlist("Unplayed") { $0.filterUnplayed = true },
            playlist("In progress") { $0.filterPartiallyPlayed = true },
            playlist("Played") { $0.filterFinished = true },
            playlist("Starred") {
                $0.filterUnplayed = true
                $0.filterPartiallyPlayed = true
                $0.filterFinished = true
                $0.filterStarred = true
            },
            playlist("Unplayed, downloaded") {
                $0.filterUnplayed = true
                $0.filterNotDownloaded = false
            },
            playlist("Unplayed, video") {
                $0.filterUnplayed = true
                $0.filterAudioVideoType = AudioVideoFilter.videoOnly.rawValue
            },
            playlist("Unplayed, last 2 weeks") {
                $0.filterUnplayed = true
                $0.filterHours = 24 * 14
            },
            playlist("Unplayed, 3 podcasts") {
                $0.filterUnplayed = true
                $0.filterAllPodcasts = false
                $0.podcastUuids = podcastUuids.prefix(3).joined(separator: ",")
            }
        ]
    }
}

private struct QueryCost: CustomStringConvertible {
    let pages: Int
    let milliseconds: Double

    var description: String {
        String(format: "%d pages, %.0f ms", pages, milliseconds)
    }
}

private extension PlaylistSort {
    var name: String {
        switch self {
        case .newestToOldest: "newest first"
        case .oldestToNewest: "oldest first"
        case .shortestToLongest: "shortest first"
        case .longestToShortest: "longest first"
        case .dragAndDrop: "custom order"
        }
    }
}

// MARK: - Library

private final class Library {
    let pool: DatabasePool
    let dataManager: DataManager
    let followedPodcastUuids: [String]
    let summary: String
    let pageCount: Int

    private init(pool: DatabasePool, name: String) throws {
        self.pool = pool
        dataManager = DataManager(dbQueue: GRDBQueue(dbPool: pool))
        followedPodcastUuids = try pool.read { db in
            try String.fetchAll(db, sql: """
                SELECT podcast.uuid FROM SJPodcast podcast JOIN SJEpisode episode ON episode.podcast_id = podcast.id
                WHERE podcast.subscribed = 1 GROUP BY podcast.id ORDER BY COUNT(*) DESC, podcast.uuid LIMIT 300
                """)
        }
        let row = try pool.read { db in try Row.fetchOne(db, sql: "SELECT COUNT(*), TOTAL(archived) FROM SJEpisode")! }
        pageCount = try pool.read { db in try Int.fetchOne(db, sql: "PRAGMA page_count") ?? 0 }
        summary = "\(name): \(row[0] as Int) episodes, \(Int(row[1] as Double)) archived, \(pageCount) pages"
    }

    /// The most episodes `findPlaylistEpisodes(limit:query:)` reads through the release date index, about a page each.
    func walkBudget(limit: Int) -> Int {
        EpisodeDataManager.boundedDateWalkRows(pageCount: pageCount, limit: limit)
    }

    /// One reader, so the loader and `cost` use the same page cache.
    private static func open(path: String) throws -> DatabasePool {
        var config = Configuration()
        config.maximumReaderCount = 1
        return try DatabasePool(path: path, configuration: config)
    }

    static func copy(of path: String) throws -> Library {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent("podcast_newDB.sqlite3").path
        for suffix in ["", "-wal"] where FileManager.default.fileExists(atPath: path + suffix) {
            try FileManager.default.copyItem(atPath: path + suffix, toPath: copy + suffix)
        }
        return try Library(pool: open(path: copy), name: path)
    }

    /// Saves `episodes` episodes released 25 minutes apart until yesterday, spread over 400 podcasts of which the last
    /// 100 are unfollowed, and archives the oldest `archivedShare` of them. The same arguments make the same library.
    static func generate(episodes: Int, archivedShare: Double) throws -> Library {
        let pool = try open(path: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite3").path)
        _ = DataManager(dbQueue: GRDBQueue(dbPool: pool))

        var random = SplitMix64(seed: 2026)
        let podcasts = 400
        let archived = Int(Double(episodes) * archivedShare)
        let newest = Date().addingTimeInterval(-86_400).timeIntervalSince1970
        try pool.write { db in
            for index in 0..<podcasts {
                try db.execute(
                    sql: "INSERT INTO SJPodcast (id, uuid, title, addedDate, subscribed) VALUES (?, ?, ?, 0, ?)",
                    arguments: [index + 1, "podcast-\(index)", "Podcast \(index)", index < 300]
                )
            }
            let insert = try db.makeStatement(sql: """
                INSERT INTO SJEpisode (id, uuid, podcastUuid, podcast_id, title, publishedDate, addedDate, duration,
                                       playingStatus, episodeStatus, archived, keepEpisode, fileType)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """)
            for index in 0..<episodes {
                let podcast = Int(random.next() % UInt64(podcasts))
                let date = newest - Double(episodes - 1 - index) * 1_500
                let isRecent = index >= episodes - 3_000
                let roll = random.next() % 1_000
                let playingStatus: PlayingStatus = roll < 5 ? .inProgress : (roll < (isRecent ? 100 : 300) ? .completed : .notPlayed)
                let downloadStatus: DownloadStatus = isRecent && random.next() % 20 == 0 ? .downloaded : .notDownloaded
                try insert.execute(arguments: [
                    // Episode IDs are random, so the table isn't in release date order.
                    Int64(bitPattern: random.next() >> 1), "episode-\(index)", "podcast-\(podcast)", podcast + 1,
                    "Episode \(index)", date, date, Double(300 + random.next() % 7_200), playingStatus.rawValue,
                    downloadStatus.rawValue, index < archived, random.next() % 1_000 == 0,
                    random.next() % 20 == 0 ? "video/mp4" : "audio/mpeg"
                ])
            }
        }
        return try Library(pool: pool, name: "Generated library, \(Int(archivedShare * 100))% archived")
    }

    /// The pages SQLite reads from disk while `body` runs, starting with an empty page cache, and the time it takes.
    func cost(_ body: () throws -> Void) throws -> QueryCost {
        try pool.read { db in
            var current: Int32 = 0, highest: Int32 = 0
            sqlite3_db_release_memory(db.sqliteConnection)
            sqlite3_db_status(db.sqliteConnection, SQLITE_DBSTATUS_CACHE_MISS, &current, &highest, 1)
        }
        let start = CFAbsoluteTimeGetCurrent()
        try body()
        let milliseconds = (CFAbsoluteTimeGetCurrent() - start) * 1000
        let pages = try pool.read { db in
            var current: Int32 = 0, highest: Int32 = 0
            sqlite3_db_status(db.sqliteConnection, SQLITE_DBSTATUS_CACHE_MISS, &current, &highest, 0)
            return Int(current)
        }
        return QueryCost(pages: pages, milliseconds: milliseconds)
    }
}

private struct SplitMix64 {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
