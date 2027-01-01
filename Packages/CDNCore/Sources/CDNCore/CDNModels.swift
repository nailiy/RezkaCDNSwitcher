import Foundation

public struct CDNNode: Codable, Identifiable, Equatable, Sendable {
    public var id: String { host ?? "auto" }
    public let name: String
    public let shortName: String
    public let subtitle: String
    public let host: String?
    public let colorKey: String

    public init(name: String, shortName: String, subtitle: String, host: String?, colorKey: String) {
        self.name = name
        self.shortName = shortName
        self.subtitle = subtitle
        self.host = host
        self.colorKey = colorKey
    }

    public static let green = CDNNode(
        name: "Green CDN",
        shortName: "Green",
        subtitle: "green.voidviral.org • США",
        host: "green.voidviral.org",
        colorKey: "green"
    )

    public static let lilac = CDNNode(
        name: "Lilac CDN",
        shortName: "Lilac",
        subtitle: "lilac.voidviral.org • США",
        host: "lilac.voidviral.org",
        colorKey: "purple"
    )

    public static let crimson = CDNNode(
        name: "Crimson CDN",
        shortName: "Crimson",
        subtitle: "crimson.voidviral.org • США",
        host: "crimson.voidviral.org",
        colorKey: "red"
    )

    public static let vermilion = CDNNode(
        name: "Vermilion CDN",
        shortName: "Vermilion",
        subtitle: "vermilion.voidviral.org • США",
        host: "vermilion.voidviral.org",
        colorKey: "red"
    )

    public static let red = CDNNode(
        name: "Red CDN",
        shortName: "Red",
        subtitle: "red.voidviral.org • США",
        host: "red.voidviral.org",
        colorKey: "red"
    )

    public static let orange = CDNNode(
        name: "Orange CDN",
        shortName: "Orange",
        subtitle: "orange.voidviral.org • США",
        host: "orange.voidviral.org",
        colorKey: "orange"
    )

    public static let scarlet = CDNNode(
        name: "Scarlet CDN",
        shortName: "Scarlet",
        subtitle: "scarlet.voidviral.org • США",
        host: "scarlet.voidviral.org",
        colorKey: "red"
    )

    public static let emerald = CDNNode(
        name: "Emerald CDN",
        shortName: "Emerald",
        subtitle: "emerald.voidviral.org • США",
        host: "emerald.voidviral.org",
        colorKey: "green"
    )

    public static let indigo = CDNNode(
        name: "Indigo CDN",
        shortName: "Indigo",
        subtitle: "indigo.voidviral.org • США",
        host: "indigo.voidviral.org",
        colorKey: "purple"
    )

    public static let maroon = CDNNode(
        name: "Maroon CDN",
        shortName: "Maroon",
        subtitle: "maroon.voidviral.org • США",
        host: "maroon.voidviral.org",
        colorKey: "red"
    )

    public static let auto = CDNNode(
        name: "Авто (без подмены)",
        shortName: "Авто",
        subtitle: "Оригинальный сервер HDRezka",
        host: nil,
        colorKey: "gray"
    )

    /// Built-in fallback list used before the first remote cdns.json sync or when offline.
    public static let presets: [CDNNode] = [
        .lilac, .crimson, .vermilion, .green, .red,
        .scarlet, .emerald, .indigo, .orange, .maroon,
        .auto
    ]

    /// Filters out unreachable nodes after ping completes and sorts live nodes fastest-first.
    /// `.auto` always remains at the bottom of the list.
    public static func visibleSorted(
        nodes: [CDNNode],
        pings: [String: CDNPingResult],
        hasCompletedPing: Bool
    ) -> [CDNNode] {
        let regular = nodes.filter { $0.host != nil }
        let autoNodes = nodes.filter { $0.host == nil }

        let filtered: [CDNNode]
        if hasCompletedPing {
            let liveOnly = regular.filter { node in
                guard let host = node.host, let ping = pings[host] else { return true }
                return ping.isReachable
            }
            // Safety: if the device itself has no connectivity and 0 nodes answered, keep full list visible
            filtered = liveOnly.isEmpty ? regular : liveOnly
        } else {
            filtered = regular
        }

        let sorted = filtered.sorted { lhs, rhs in
            let lMs = lhs.host.flatMap { pings[$0]?.latencyMs } ?? Int.max
            let rMs = rhs.host.flatMap { pings[$0]?.latencyMs } ?? Int.max
            if lMs != rMs { return lMs < rMs }
            return lhs.shortName < rhs.shortName
        }

        return sorted + autoNodes
    }
}

public struct RemoteCDNNodeDTO: Codable, Equatable, Sendable {
    public let host: String
    public let name: String?
    public let shortName: String?
    public let region: String?
    public let colorKey: String?

    public func toCDNNode() -> CDNNode? {
        guard let cleanHost = CDNRewriter.normalizeHost(host) else { return nil }
        let fallbackShort = cleanHost.components(separatedBy: ".").first?.capitalized ?? cleanHost
        let short = (shortName?.isEmpty == false) ? shortName! : fallbackShort
        let displayName = (name?.isEmpty == false) ? name! : "\(short) CDN"
        let subtitle: String
        if let region, !region.isEmpty {
            subtitle = "\(cleanHost) • \(region)"
        } else {
            subtitle = cleanHost
        }
        return CDNNode(
            name: displayName,
            shortName: short,
            subtitle: subtitle,
            host: cleanHost,
            colorKey: colorKey ?? "blue"
        )
    }
}

public struct RemoteCDNListDTO: Codable, Equatable, Sendable {
    public let version: Int?
    public let updatedAt: String?
    public let nodes: [RemoteCDNNodeDTO]

    enum CodingKeys: String, CodingKey {
        case version
        case updatedAt = "updated_at"
        case nodes
    }
}

public struct CDNPingResult: Equatable, Sendable {
    public let host: String
    public let latencyMs: Int?
    public let isReachable: Bool

    public init(host: String, latencyMs: Int?, isReachable: Bool) {
        self.host = host
        self.latencyMs = latencyMs
        self.isReachable = isReachable
    }
}

public struct CDNFailoverNotice: Equatable, Sendable {
    public let fromHost: String
    public let toHost: String
    public let toShortName: String
    public let latencyMs: Int?
    public let at: Date

    public init(fromHost: String, toHost: String, toShortName: String, latencyMs: Int?, at: Date = Date()) {
        self.fromHost = fromHost
        self.toHost = toHost
        self.toShortName = toShortName
        self.latencyMs = latencyMs
        self.at = at
    }

    public var fromShortName: String {
        fromHost.components(separatedBy: ".").first?.capitalized ?? fromHost
    }

    public var displayMessage: String {
        let msPart = latencyMs.map { " (\($0) мс)" } ?? ""
        return "\(fromShortName) недоступен → выбран \(toShortName)\(msPart)"
    }
}

public struct CDNRewriteStats: Equatable, Sendable {
    public var rewrittenCount: Int
    public var lastOriginalHost: String?
    public var lastTargetHost: String?

    public init(rewrittenCount: Int = 0, lastOriginalHost: String? = nil, lastTargetHost: String? = nil) {
        self.rewrittenCount = rewrittenCount
        self.lastOriginalHost = lastOriginalHost
        self.lastTargetHost = lastTargetHost
    }
}
