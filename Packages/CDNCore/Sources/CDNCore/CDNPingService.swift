import Foundation

public struct CDNRefreshSummary: Sendable {
    public let nodes: [CDNNode]
    public let pings: [String: CDNPingResult]
    public let failover: CDNFailoverNotice?
    public let syncedFromRemote: Bool

    public init(
        nodes: [CDNNode],
        pings: [String: CDNPingResult],
        failover: CDNFailoverNotice?,
        syncedFromRemote: Bool
    ) {
        self.nodes = nodes
        self.pings = pings
        self.failover = failover
        self.syncedFromRemote = syncedFromRemote
    }
}

public final class CDNPingService: Sendable {
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4.5
        config.timeoutIntervalForResource = 5.0
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        self.session = URLSession(configuration: config)
    }

    public func ping(host: String) async -> CDNPingResult {
        guard let clean = CDNRewriter.normalizeHost(host),
              let url = URL(string: "https://\(clean)/") else {
            return CDNPingResult(host: host, latencyMs: nil, isReachable: false)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        // Tag our own ping requests so our URLSession swizzle never rewrites pings!
        request.setValue("1", forHTTPHeaderField: "X-RezkaCDN-Internal-Ping")

        let start = Date()
        do {
            let (_, response) = try await session.data(for: request)
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000.0))
            // voidviral CDN nodes return 401/403/404 on bare "/" without a stream token — any HTTP response means reachable
            let reachable = (response as? HTTPURLResponse) != nil
            return CDNPingResult(host: clean, latencyMs: reachable ? ms : nil, isReachable: reachable)
        } catch {
            return CDNPingResult(host: clean, latencyMs: nil, isReachable: false)
        }
    }

    public func pingAll(hosts: [String]) async -> [String: CDNPingResult] {
        await withTaskGroup(of: CDNPingResult.self) { group in
            for host in hosts {
                group.addTask {
                    await self.ping(host: host)
                }
            }
            var map: [String: CDNPingResult] = [:]
            for await res in group {
                map[res.host] = res
            }
            return map
        }
    }

    /// Pulls the latest cdns.json from GitHub, pings all candidate nodes from this device,
    /// and automatically fails over to the fastest live node if the current selection is down.
    public func refreshAndFailover(
        store: CDNStore = .shared,
        remoteService: CDNRemoteListService = CDNRemoteListService()
    ) async -> CDNRefreshSummary {
        var synced = false
        if let remoteNodes = await remoteService.fetchLatestNodes() {
            store.updateRemoteNodes(remoteNodes)
            synced = true
        }

        let all = store.allNodes
        let hosts = all.compactMap(\.host)
        let pings = await pingAll(hosts: hosts)
        let failover = store.applyAutoFailover(pings: pings)

        return CDNRefreshSummary(
            nodes: store.allNodes,
            pings: pings,
            failover: failover,
            syncedFromRemote: synced
        )
    }
}
