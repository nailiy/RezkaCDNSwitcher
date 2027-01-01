import Foundation

public final class CDNStore: @unchecked Sendable {
    public static let shared = CDNStore()

    private let lock = NSLock()
    private let defaults: UserDefaults
    private let selectedHostKey = "RezkaCDNSwitcher.selectedHost.v1"
    private let hasInitializedKey = "RezkaCDNSwitcher.initialized.v1"
    private let customHostsKey = "RezkaCDNSwitcher.customHosts.v1"
    private let remoteNodesKey = "RezkaCDNSwitcher.remoteNodes.v1"
    private let remoteSyncedAtKey = "RezkaCDNSwitcher.remoteSyncedAt.v1"

    private var stats = CDNRewriteStats()
    private var failoverNotice: CDNFailoverNotice?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if !defaults.bool(forKey: hasInitializedKey) {
            defaults.set(CDNNode.lilac.host, forKey: selectedHostKey)
            defaults.set(true, forKey: hasInitializedKey)
        }
    }

    public var selectedHost: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            let raw = defaults.string(forKey: selectedHostKey)
            return raw.flatMap(CDNRewriter.normalizeHost)
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            if let clean = newValue.flatMap(CDNRewriter.normalizeHost) {
                defaults.set(clean, forKey: selectedHostKey)
            } else {
                defaults.removeObject(forKey: selectedHostKey)
            }
            // Clear stale failover notice when user manually selects a node
            failoverNotice = nil
        }
    }

    public var customHosts: [String] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.stringArray(forKey: customHostsKey) ?? []
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            defaults.set(newValue, forKey: customHostsKey)
        }
    }

    public var cachedRemoteNodes: [CDNNode] {
        lock.lock()
        defer { lock.unlock() }
        guard let data = defaults.data(forKey: remoteNodesKey),
              let decoded = try? JSONDecoder().decode([CDNNode].self, from: data),
              !decoded.isEmpty else {
            return []
        }
        return decoded
    }

    public var lastRemoteSyncDate: Date? {
        lock.lock()
        defer { lock.unlock() }
        return defaults.object(forKey: remoteSyncedAtKey) as? Date
    }

    public func updateRemoteNodes(_ nodes: [CDNNode]) {
        let cleanNodes = nodes.filter { $0.host != nil }
        guard !cleanNodes.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        if let data = try? JSONEncoder().encode(cleanNodes) {
            defaults.set(data, forKey: remoteNodesKey)
            defaults.set(Date(), forKey: remoteSyncedAtKey)
        }
    }

    public var allNodes: [CDNNode] {
        let baseNodes: [CDNNode]
        let remote = cachedRemoteNodes
        if !remote.isEmpty {
            baseNodes = remote
        } else {
            baseNodes = CDNNode.presets.filter { $0.host != nil }
        }

        var list = baseNodes
        var seen = Set(list.compactMap(\.host))

        // Preserve user's custom hosts
        for host in customHosts {
            guard !seen.contains(host) else { continue }
            seen.insert(host)
            let short = host.components(separatedBy: ".").first?.capitalized ?? host
            list.append(CDNNode(name: "\(short) (свой)", shortName: short, subtitle: host, host: host, colorKey: "purple"))
        }

        // If user currently selected a host not present in remote list (e.g. recently went offline on GitHub),
        // include it so ping + auto-failover can inspect it and switch cleanly if needed.
        if let selected = selectedHost, !seen.contains(selected) {
            seen.insert(selected)
            let short = selected.components(separatedBy: ".").first?.capitalized ?? selected
            list.append(CDNNode(name: "\(short) CDN", shortName: short, subtitle: selected, host: selected, colorKey: "blue"))
        }

        list.append(.auto)
        return list
    }

    public func addCustomHost(_ raw: String) -> String? {
        guard let clean = CDNRewriter.normalizeHost(raw) else { return nil }
        var current = customHosts
        let builtInHosts = Set(allNodes.compactMap(\.host))
        if !current.contains(clean) && !builtInHosts.contains(clean) {
            current.append(clean)
            customHosts = current
        }
        selectedHost = clean
        return clean
    }

    public func removeCustomHost(_ host: String) {
        var current = customHosts
        current.removeAll { $0 == host }
        customHosts = current
        if selectedHost == host {
            selectedHost = allNodes.first(where: { $0.host != nil })?.host
        }
    }

    /// Variant A auto-failover: if the currently selected host is unreachable, automatically switch
    /// to the fastest reachable node in `pings`. Never modifies explicit `.auto` (nil) mode.
    @discardableResult
    public func applyAutoFailover(pings: [String: CDNPingResult]) -> CDNFailoverNotice? {
        guard let current = selectedHost else { return nil }
        if let currentPing = pings[current], currentPing.isReachable {
            return nil
        }

        let candidates = allNodes.filter { node in
            guard let host = node.host, host != current, let ping = pings[host] else { return false }
            return ping.isReachable
        }

        guard let best = candidates.min(by: { lhs, rhs in
            let lMs = lhs.host.flatMap { pings[$0]?.latencyMs } ?? Int.max
            let rMs = rhs.host.flatMap { pings[$0]?.latencyMs } ?? Int.max
            return lMs < rMs
        }), let bestHost = best.host else {
            return nil
        }

        let bestMs = pings[bestHost]?.latencyMs
        let notice = CDNFailoverNotice(
            fromHost: current,
            toHost: bestHost,
            toShortName: best.shortName,
            latencyMs: bestMs
        )

        lock.lock()
        defaults.set(bestHost, forKey: selectedHostKey)
        failoverNotice = notice
        lock.unlock()

        return notice
    }

    public func latestFailoverNotice() -> CDNFailoverNotice? {
        lock.lock()
        defer { lock.unlock() }
        return failoverNotice
    }

    public func clearFailoverNotice() {
        lock.lock()
        defer { lock.unlock() }
        failoverNotice = nil
    }

    public func recordRewrite(from originalHost: String, to targetHost: String, count: Int = 1) {
        lock.lock()
        defer { lock.unlock() }
        stats.rewrittenCount += count
        stats.lastOriginalHost = originalHost
        stats.lastTargetHost = targetHost
    }

    public func currentStats() -> CDNRewriteStats {
        lock.lock()
        defer { lock.unlock() }
        return stats
    }

    public func resetStats() {
        lock.lock()
        defer { lock.unlock() }
        stats = CDNRewriteStats()
    }
}
