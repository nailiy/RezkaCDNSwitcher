import Foundation
import XCTest
@testable import CDNCore

final class CDNCoreTests: XCTestCase {
    func testRewriteDirectAndSubdomainURLs() {
        let moscow = URL(string: "https://locust.voidviral.org/tok/seg-1.ts")!
        let res = CDNRewriter.rewriteURL(moscow, overrideHost: "lilac.voidviral.org")
        XCTAssertEqual(res?.url.absoluteString, "https://lilac.voidviral.org/tok/seg-1.ts")
        XCTAssertEqual(res?.originalHost, "locust.voidviral.org")

        XCTAssertNil(CDNRewriter.rewriteURL(moscow, overrideHost: nil))
        XCTAssertNil(CDNRewriter.rewriteURL(URL(string: "https://api.hdrezka.tech/test")!, overrideHost: "lilac.voidviral.org"))
    }

    func testRewriteM3U8Playlist() {
        let input = "#EXTM3U\nhttps://voidviral.org/a/manifest.m3u8\nhttps://storm.voidviral.org/b/manifest.m3u8\n"
        let out = CDNRewriter.rewritePlaylistText(input, overrideHost: "crimson.voidviral.org")
        XCTAssertEqual(out?.count, 2)
        XCTAssertTrue(out?.text.contains("https://crimson.voidviral.org/a/manifest.m3u8") == true)
        XCTAssertTrue(out?.text.contains("https://crimson.voidviral.org/b/manifest.m3u8") == true)
    }

    func testRewriteInfuseURL() {
        let infuse = URL(string: "infuse://x-callback-url/play?url=https%3A%2F%2Fvoidviral.org%2Ftok%2Ffilm.m3u8")!
        let out = CDNRewriter.rewriteInfuseURL(infuse, overrideHost: "vermilion.voidviral.org")
        XCTAssertNotNil(out)
        XCTAssertTrue(out?.url.absoluteString.contains("vermilion.voidviral.org") == true)
    }

    func testRemoteDecodeAutoFailoverAndVisibleSorting() {
        let json = """
        {
          "version": 1,
          "updated_at": "2026-12-25T16:53:00Z",
          "nodes": [
            {"host": "green.voidviral.org", "name": "Green CDN", "shortName": "Green", "region": "США", "colorKey": "green"},
            {"host": "lilac.voidviral.org", "name": "Lilac CDN", "shortName": "Lilac", "region": "США", "colorKey": "purple"}
          ]
        }
        """.data(using: .utf8)!

        let nodes = CDNRemoteListService.decodeNodes(from: json)!
        XCTAssertEqual(nodes.count, 2)

        let suite = "CDNCoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = CDNStore(defaults: defaults)
        store.updateRemoteNodes(nodes)
        store.selectedHost = "blue.voidviral.org"

        let pings: [String: CDNPingResult] = [
            "blue.voidviral.org": CDNPingResult(host: "blue.voidviral.org", latencyMs: nil, isReachable: false),
            "green.voidviral.org": CDNPingResult(host: "green.voidviral.org", latencyMs: 410, isReachable: true),
            "lilac.voidviral.org": CDNPingResult(host: "lilac.voidviral.org", latencyMs: 305, isReachable: true)
        ]

        let failover = store.applyAutoFailover(pings: pings)
        XCTAssertEqual(failover?.toHost, "lilac.voidviral.org")
        XCTAssertEqual(store.selectedHost, "lilac.voidviral.org")

        let visible = CDNNode.visibleSorted(nodes: store.allNodes, pings: pings, hasCompletedPing: true)
        XCTAssertEqual(visible.compactMap(\.host), ["lilac.voidviral.org", "green.voidviral.org"])
        XCTAssertEqual(visible.last?.id, "auto")
    }
}
