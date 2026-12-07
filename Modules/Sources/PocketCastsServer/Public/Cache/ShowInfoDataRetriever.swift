import Foundation
import PocketCastsUtils

/// Request information about an episode using the show notes endpoint
public actor ShowInfoDataRetriever {
    private var dataRequestMap: [String: Task<Data, Error>] = [:]

    private let cache: URLCache
    private let session: URLSession

    public init(
        session: URLSession = .shared,
        cache: URLCache = URLCache(memoryCapacity: 1.megabytes, diskCapacity: 100.megabytes, diskPath: "show_notes")
    ) {
        self.session = session
        self.cache = cache
    }

    /// Try to load episode data from the network
    /// Falls back to cache if URLSession reports no connection
    /// - Parameters:
    ///   - podcastUuid: The podcast UUID
    ///   - episodeUuid: The episode UUID
    ///   - useCacheOnly: If true, skip the network request and only check cache
    public func loadEpisodeDataFromCache(
        for podcastUuid: String,
        episodeUuid: String,
        useCacheOnly: Bool = false
    ) async throws -> String? {
        if useCacheOnly {
            let url = ServerHelper.asUrl(ServerConstants.Urls.cache() + "mobile/show_notes/full/\(podcastUuid)")
            let request = URLRequest(url: url)

            if let cachedResponse = cache.cachedResponse(for: request),
                let metadata = extractMetadata(for: episodeUuid, from: cachedResponse.data) {
                FileLog.shared.addMessage("Show Info: returning cached data for episode \(episodeUuid)")
                return metadata
            }
            return nil
        }

        do {
            let data = try await loadShowInfoData(for: podcastUuid)
            return extractMetadata(for: episodeUuid, from: data)
        } catch {
            FileLog.shared.addMessage("Show Info: request failed, falling back to cache for episode \(episodeUuid)")
            return try await loadEpisodeDataFromCache(for: podcastUuid, episodeUuid: episodeUuid, useCacheOnly: true)
        }
    }

    public func loadShowInfoData(
        for podcastUuid: String
    ) async throws -> Data {
        if let task = dataRequestMap[podcastUuid] {
            return try await task.value
        }

        let url = ServerHelper.asUrl(ServerConstants.Urls.cache() + "mobile/show_notes/full/\(podcastUuid)")
        let cachePolicy: URLRequest.CachePolicy = .reloadRevalidatingCacheData
        var request = URLRequest(url: url, cachePolicy: cachePolicy)
        request.addLocalizationHeaders()
        request.addUserAgent()

        if let cachedResponse = cache.cachedResponse(for: URLRequest(url: url)) {
            if let etag = cachedResponse.response.etag {
                request.setValue(etag, forHTTPHeaderField: ServerConstants.HttpHeaders.ifNoneMatch)
            }

            if let lastModified = cachedResponse.response.lastModified {
                request.setValue(lastModified, forHTTPHeaderField: ServerConstants.HttpHeaders.ifModifiedSince)
            }
        }

        FileLog.shared.addMessage("Show Info: requesting info for podcast \(podcastUuid)")

        let task = Task<Data, Error> { [weak self, request] in
            guard let self else { throw TaskError.nilSelf }

            do {
                let (data, response) = try await session.data(for: request)

                if response.extractStatusCode() == 200 {
                    let responseToCache = CachedURLResponse(response: response, data: data)
                    cache.storeCachedResponse(responseToCache, for: request)
                    FileLog.shared.addMessage("Show Info: request succeeded for podcast \(podcastUuid).")
                } else if let data = cache.cachedResponse(for: request)?.data {
                    await setDataRequestMapToNil(for: podcastUuid)
                    FileLog.shared.addMessage("Show Info: request failed for podcast \(podcastUuid). Returning cached data")
                    return data
                }

                await setDataRequestMapToNil(for: podcastUuid)
                return data
            } catch {
                FileLog.shared.addMessage("Show Info: request failed for podcast \(podcastUuid): \(error.localizedDescription). Returning cached data")
                await setDataRequestMapToNil(for: podcastUuid)
                throw error
            }
        }
        dataRequestMap[podcastUuid] = task

        return try await task.value
    }

    private func setDataRequestMapToNil(for podcastUuid: String) {
        dataRequestMap[podcastUuid] = nil
    }

    private func extractMetadata(for episodeUuid: String, from data: Data) -> String? {
        if let showInfo = try? (JSONSerialization.jsonObject(with: data, options: []) as? [String: Any])?["podcast"] as? [String: Any],
           let episodes = showInfo["episodes"] as? [Any] {
            // Return the JSON string for the requested episode
            if let episode = episodes.first(where: { (($0 as? [String: Any])?["uuid"] as? String) == episodeUuid }),
               let jsonData = try? JSONSerialization.data(withJSONObject: episode),
               let jsonString = String(data: jsonData, encoding: .utf8) {
                return jsonString
            }
        }

        return nil
    }
}

public enum TaskError: Error {
    case nilSelf
}
