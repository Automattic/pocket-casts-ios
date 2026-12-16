import Foundation
import PocketCastsUtils

/// Request information about an episode using the show notes endpoint
public actor ShowInfoDataRetriever {
    private var dataRequestMap: [String: Task<Data, Error>] = [:]

    private let cache: URLCache

    public init() {
        cache = URLCache(memoryCapacity: 1.megabytes, diskCapacity: 100.megabytes, diskPath: "show_notes")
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
            return try await loadEpisodeData(for: podcastUuid, episodeUuid: episodeUuid)
        } catch {
            if isNetworkUnavailableError(error) {
                FileLog.shared.addMessage("Show Info: network unavailable, falling back to cache for episode \(episodeUuid)")
                return try await loadEpisodeDataFromCache(for: podcastUuid, episodeUuid: episodeUuid, useCacheOnly: true)
            }
            throw error
        }
    }

    private func isNetworkUnavailableError(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && (
            nsError.code == NSURLErrorNotConnectedToInternet ||
            nsError.code == NSURLErrorNetworkConnectionLost ||
            nsError.code == NSURLErrorDataNotAllowed ||
            nsError.code == NSURLErrorTimedOut
        )
    }

    public func loadShowInfoData(
        for podcastUuid: String
    ) async throws -> Data {
        if let task = dataRequestMap[podcastUuid] {
            return try await task.value
        }

        let url = ServerHelper.asUrl(ServerConstants.Urls.cache() + "mobile/show_notes/full/\(podcastUuid)")
        // The cache is read and written under the bare URL only. Looked up with the full request,
        // URLCache can miss an entry stored by an earlier app version (the User-Agent carries the
        // version), so the validators and the 304 body must come from this one lookup.
        let cacheKey = URLRequest(url: url)
        let cachedData = cache.cachedResponse(for: cacheKey).map { cachedResponse in
            (data: cachedResponse.data, etag: cachedResponse.response.etag, lastModified: cachedResponse.response.lastModified)
        }

        // This cache does the revalidation, so keep URLSession's own cache out of it.
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.addLocalizationHeaders()
        request.addUserAgent()

        if let cachedData {
            if let etag = cachedData.etag {
                request.setValue(etag, forHTTPHeaderField: ServerConstants.HttpHeaders.ifNoneMatch)
            }

            if let lastModified = cachedData.lastModified {
                request.setValue(lastModified, forHTTPHeaderField: ServerConstants.HttpHeaders.ifModifiedSince)
            }
        }

        FileLog.shared.addMessage("Show Info: requesting info for podcast \(podcastUuid)")

        let task = Task<Data, Error> { [weak self, request, cacheKey, cachedData] in
            guard let self else { throw TaskError.nilSelf }

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let statusCode = response.extractStatusCode()

                if statusCode == 200 {
                    let responseToCache = CachedURLResponse(response: response, data: data)
                    cache.storeCachedResponse(responseToCache, for: cacheKey)
                    FileLog.shared.addMessage("Show Info: request succeeded for podcast \(podcastUuid).")
                } else if let cachedData {
                    await setDataRequestMapToNil(for: podcastUuid)
                    let reason = statusCode == 304 ? "not modified" : "request failed with status \(statusCode)"
                    FileLog.shared.addMessage("Show Info: \(reason) for podcast \(podcastUuid). Returning cached data")
                    return cachedData.data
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

    private func loadEpisodeData(
        for podcastUuid: String,
        episodeUuid: String
    ) async throws -> String? {
        if let data = try? await loadShowInfoData(for: podcastUuid) {
            return extractMetadata(for: episodeUuid, from: data)
        }

        return nil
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
