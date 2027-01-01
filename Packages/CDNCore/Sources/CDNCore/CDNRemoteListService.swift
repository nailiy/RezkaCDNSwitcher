import Foundation

public final class CDNRemoteListService: Sendable {
    public static let defaultFeedURL = URL(
        string: "https://raw.githubusercontent.com/nailiy/RezkaCDNSwitcher/main/cdns.json"
    )!

    private let feedURL: URL
    private let session: URLSession

    public init(feedURL: URL = CDNRemoteListService.defaultFeedURL) {
        self.feedURL = feedURL
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5.0
        config.timeoutIntervalForResource = 7.0
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        self.session = URLSession(configuration: config)
    }

    public func fetchLatestNodes() async -> [CDNNode]? {
        var request = URLRequest(url: feedURL)
        request.httpMethod = "GET"
        request.setValue("RezkaCDNSwitcher/1.1", forHTTPHeaderField: "User-Agent")
        // Ensure our own NSURLSession swizzle never intercepts feed fetches
        request.setValue("1", forHTTPHeaderField: "X-RezkaCDN-Internal-Ping")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            return Self.decodeNodes(from: data)
        } catch {
            return nil
        }
    }

    public static func decodeNodes(from data: Data) -> [CDNNode]? {
        guard let dto = try? JSONDecoder().decode(RemoteCDNListDTO.self, from: data) else {
            return nil
        }
        let nodes = dto.nodes.compactMap { $0.toCDNNode() }
        return nodes.isEmpty ? nil : nodes
    }
}
