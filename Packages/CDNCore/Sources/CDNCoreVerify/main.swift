import Foundation
import CDNCore

@main
struct CDNCoreVerify {
    static func assertEqual<T: Equatable>(_ a: T, _ b: T, _ label: String) {
        guard a == b else {
            fputs("FAIL [\(label)]: expected \(b), got \(a)\n", stderr)
            exit(1)
        }
    }

    static func assertTrue(_ cond: Bool, _ label: String) {
        guard cond else {
            fputs("FAIL [\(label)]\n", stderr)
            exit(1)
        }
    }

    static func main() {
        // 1. Host normalization
        assertEqual(CDNRewriter.normalizeHost("  HTTPS://Lilac.VoidViral.org/path "), "lilac.voidviral.org", "normalize URL")
        assertEqual(CDNRewriter.normalizeHost("*.voidviral.org."), "voidviral.org", "normalize wildcard")
        assertEqual(CDNRewriter.normalizeHost("badhost"), nil, "reject invalid")

        // 2. Direct URL rewrite
        let rootURL = URL(string: "https://voidviral.org/tok123/1/2/movie.mp4:hls:manifest.m3u8")!
        let r1 = CDNRewriter.rewriteURL(rootURL, overrideHost: "lilac.voidviral.org")
        assertEqual(r1?.url.absoluteString, "https://lilac.voidviral.org/tok123/1/2/movie.mp4:hls:manifest.m3u8", "rewrite root voidviral")
        assertEqual(r1?.originalHost, "voidviral.org", "orig host root")

        let moscowURL = URL(string: "https://locust.voidviral.org/tok123/seg-1.ts")!
        let r2 = CDNRewriter.rewriteURL(moscowURL, overrideHost: "crimson.voidviral.org")
        assertEqual(r2?.url.absoluteString, "https://crimson.voidviral.org/tok123/seg-1.ts", "rewrite moscow subdomain")
        assertTrue(CDNRewriter.rewriteURL(moscowURL, overrideHost: nil) == nil, "auto mode is no-op")

        // 3. M3U8 playlist rewrite
        let m3u8 = "#EXTM3U\nhttps://voidviral.org/abc/1080.mp4:hls:manifest.m3u8\nhttps://storm.voidviral.org/abc/720.mp4:hls:manifest.m3u8\n"
        let pl = CDNRewriter.rewritePlaylistText(m3u8, overrideHost: "vermilion.voidviral.org")
        assertEqual(pl?.count, 2, "rewrote 2 playlist URLs")
        assertTrue(pl?.text.contains("https://vermilion.voidviral.org/abc/1080.mp4:hls:manifest.m3u8") == true, "playlist rewritten")

        // 4. Infuse deep-link rewrite
        let infuse = URL(string: "infuse://x-callback-url/play?url=https%3A%2F%2Fvoidviral.org%2Ftok%2Fmovie.m3u8")!
        let rInf = CDNRewriter.rewriteInfuseURL(infuse, overrideHost: "lilac.voidviral.org")
        assertTrue(rInf?.url.absoluteString.contains("lilac.voidviral.org") == true, "infuse rewritten")

        // 5. Remote cdns.json decoding
        let sampleJSON = """
        {
          "version": 1,
          "updated_at": "2026-12-25T16:53:00Z",
          "nodes": [
            {"host": "lilac.voidviral.org", "name": "Lilac CDN", "shortName": "Lilac", "region": "США", "colorKey": "purple"},
            {"host": "crimson.voidviral.org", "name": "Crimson CDN", "shortName": "Crimson", "region": "США", "colorKey": "red"},
            {"host": "green.voidviral.org", "name": "Green CDN", "shortName": "Green", "region": "США", "colorKey": "green"}
          ]
        }
        """.data(using: .utf8)!
        let decodedNodes = CDNRemoteListService.decodeNodes(from: sampleJSON)
        assertEqual(decodedNodes?.count, 3, "decoded 3 remote nodes")
        assertEqual(decodedNodes?.first?.host, "lilac.voidviral.org", "first decoded host")

        // 6. Auto-failover (Variant A) + hide offline + fastest-first sorting
        let suite = "CDNCoreVerify.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CDNStore(defaults: defaults)
        store.updateRemoteNodes(decodedNodes!)
        store.selectedHost = "blue.voidviral.org" // simulate old dead selection

        let pings: [String: CDNPingResult] = [
            "blue.voidviral.org": CDNPingResult(host: "blue.voidviral.org", latencyMs: nil, isReachable: false),
            "green.voidviral.org": CDNPingResult(host: "green.voidviral.org", latencyMs: 420, isReachable: true),
            "lilac.voidviral.org": CDNPingResult(host: "lilac.voidviral.org", latencyMs: 310, isReachable: true),
            "crimson.voidviral.org": CDNPingResult(host: "crimson.voidviral.org", latencyMs: 350, isReachable: true)
        ]

        let notice = store.applyAutoFailover(pings: pings)
        assertTrue(notice != nil, "failover triggered for dead blue")
        assertEqual(notice?.fromHost, "blue.voidviral.org", "failover from blue")
        assertEqual(notice?.toHost, "lilac.voidviral.org", "failover picked fastest lilac")
        assertEqual(store.selectedHost, "lilac.voidviral.org", "store updated selectedHost to lilac")

        // Hide offline & sort fastest first
        let visible = CDNNode.visibleSorted(nodes: store.allNodes, pings: pings, hasCompletedPing: true)
        assertEqual(visible.compactMap(\.host), ["lilac.voidviral.org", "crimson.voidviral.org", "green.voidviral.org"], "offline blue hidden & sorted fastest-first")
        assertEqual(visible.last?.id, "auto", "auto stays at bottom")

        // Explicit Auto mode must NEVER be overridden by failover
        store.selectedHost = nil
        assertTrue(store.applyAutoFailover(pings: pings) == nil, "auto mode untouched by failover")
        assertEqual(store.selectedHost, nil, "still auto mode")

        print("ALL 6 CDNCORE V2 VERIFICATION SUITES PASSED!")
    }
}
