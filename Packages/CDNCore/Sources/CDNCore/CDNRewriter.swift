import Foundation

public enum CDNRewriter {
    public static let defaultTargetRoots: [String] = [
        "voidviral.org",
        "voidboost.cc",
        "voidboost.net"
    ]

    public static func normalizeHost(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty else { return nil }
        if s.contains("://"), let url = URL(string: s), let host = url.host {
            s = host.lowercased()
        } else {
            if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
            if let colon = s.firstIndex(of: ":") { s = String(s[..<colon]) }
        }
        if s.hasPrefix("*.") { s = String(s.dropFirst(2)) }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        guard !s.isEmpty, s.contains(".") else { return nil }
        return s
    }

    public static func matchesTargetRoot(_ host: String, roots: [String] = defaultTargetRoots) -> Bool {
        let h = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        for root in roots {
            guard let cleanRoot = normalizeHost(root) else { continue }
            if h == cleanRoot || h.hasSuffix("." + cleanRoot) {
                return true
            }
        }
        return false
    }

    /// Rewrites a direct stream URL (e.g. `https://voidviral.org/...` or `https://locust.voidviral.org/...`)
    /// to the selected CDN host (e.g. `https://green.voidviral.org/...`).
    /// Returns `(rewrittenURL, originalHost)` if modified, otherwise `nil`.
    public static func rewriteURL(
        _ url: URL,
        overrideHost: String?,
        roots: [String] = defaultTargetRoots
    ) -> (url: URL, originalHost: String)? {
        guard let rawOverride = overrideHost,
              let cleanOverride = normalizeHost(rawOverride),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              var comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = comps.host,
              matchesTargetRoot(host, roots: roots) else {
            return nil
        }

        let lowerHost = host.lowercased()
        guard lowerHost != cleanOverride else { return nil }

        comps.scheme = "https"
        comps.host = cleanOverride
        guard let nextURL = comps.url else { return nil }
        return (nextURL, lowerHost)
    }

    /// Rewrites all matching `voidviral.org` / `*.voidviral.org` URLs inside an M3U8 playlist or JSON text.
    /// Returns `(updatedText, replacementsCount, firstOriginalHost)` if changed.
    public static func rewritePlaylistText(
        _ text: String,
        overrideHost: String?,
        roots: [String] = defaultTargetRoots
    ) -> (text: String, count: Int, firstOriginalHost: String?)? {
        guard let rawOverride = overrideHost,
              let cleanOverride = normalizeHost(rawOverride) else {
            return nil
        }

        var updated = text
        var totalReplacements = 0
        var firstHost: String?

        for root in roots {
            guard let cleanRoot = normalizeHost(root) else { continue }
            let escaped = NSRegularExpression.escapedPattern(for: cleanRoot)
            let pattern = #"https?://((?:[a-zA-Z0-9-]+\.)*"# + escaped + #")(?=[:/"'\s\\]|$)"#
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let ns = updated as NSString
            let matches = regex.matches(in: updated, range: NSRange(location: 0, length: ns.length))
            guard !matches.isEmpty else { continue }

            let mutable = NSMutableString(string: updated)
            for match in matches.reversed() {
                let matchedHost = ns.substring(with: match.range(at: 1)).lowercased()
                if matchedHost == cleanOverride { continue }
                if firstHost == nil { firstHost = matchedHost }
                mutable.replaceCharacters(in: match.range, with: "https://\(cleanOverride)")
                totalReplacements += 1
            }
            updated = mutable as String
        }

        guard totalReplacements > 0 else { return nil }
        return (updated, totalReplacements, firstHost)
    }

    /// Rewrites the embedded `url=` query parameter inside an `infuse://x-callback-url/play?url=...` link.
    public static func rewriteInfuseURL(
        _ url: URL,
        overrideHost: String?,
        roots: [String] = defaultTargetRoots
    ) -> (url: URL, originalHost: String)? {
        guard url.scheme?.lowercased() == "infuse",
              var comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              var items = comps.queryItems else {
            return nil
        }

        var changedOriginalHost: String?
        for idx in items.indices {
            guard items[idx].name.lowercased() == "url",
                  let rawInner = items[idx].value,
                  let innerURL = URL(string: rawInner),
                  let rewritten = rewriteURL(innerURL, overrideHost: overrideHost, roots: roots) else {
                continue
            }
            items[idx].value = rewritten.url.absoluteString
            changedOriginalHost = rewritten.originalHost
        }

        guard let orig = changedOriginalHost else { return nil }
        comps.queryItems = items
        guard let nextURL = comps.url else { return nil }
        return (nextURL, orig)
    }
}
