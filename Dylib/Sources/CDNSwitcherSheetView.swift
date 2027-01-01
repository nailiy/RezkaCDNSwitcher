import SwiftUI
import CDNCore

@MainActor
final class CDNSwitcherViewModel: ObservableObject {
    @Published var allNodes: [CDNNode]
    @Published var selectedHost: String?
    @Published var pings: [String: CDNPingResult] = [:]
    @Published var isRefreshing: Bool = false
    @Published var hasCompletedPing: Bool = false
    @Published var syncedFromRemote: Bool = false
    @Published var failoverNotice: CDNFailoverNotice?
    @Published var stats: CDNRewriteStats
    @Published var customHostInput: String = ""

    private let store: CDNStore
    private let pingService: CDNPingService
    private let remoteService: CDNRemoteListService

    init(
        store: CDNStore = .shared,
        pingService: CDNPingService = CDNPingService(),
        remoteService: CDNRemoteListService = CDNRemoteListService()
    ) {
        self.store = store
        self.pingService = pingService
        self.remoteService = remoteService
        self.allNodes = store.allNodes
        self.selectedHost = store.selectedHost
        self.stats = store.currentStats()
        self.failoverNotice = store.latestFailoverNotice()
    }

    var visibleNodes: [CDNNode] {
        CDNNode.visibleSorted(
            nodes: allNodes,
            pings: pings,
            hasCompletedPing: hasCompletedPing
        )
    }

    var liveCount: Int {
        visibleNodes.filter { $0.host != nil }.count
    }

    var hiddenOfflineCount: Int {
        guard hasCompletedPing else { return 0 }
        let totalHosts = allNodes.filter { $0.host != nil }.count
        return max(0, totalHosts - liveCount)
    }

    var activeNode: CDNNode {
        allNodes.first(where: { $0.host == selectedHost }) ?? .auto
    }

    var activePingText: String? {
        guard let host = selectedHost, let res = pings[host] else { return nil }
        if res.isReachable, let ms = res.latencyMs {
            return "\(ms) мс"
        }
        return "недоступен"
    }

    func select(_ host: String?) {
        store.selectedHost = host
        selectedHost = store.selectedHost
        failoverNotice = nil
        stats = store.currentStats()
    }

    func addCustomHost() {
        guard let added = store.addCustomHost(customHostInput) else { return }
        customHostInput = ""
        allNodes = store.allNodes
        selectedHost = added
        failoverNotice = nil
        Task {
            let result = await pingService.ping(host: added)
            pings[added] = result
        }
    }

    func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        stats = store.currentStats()

        let summary = await pingService.refreshAndFailover(
            store: store,
            remoteService: remoteService
        )

        allNodes = summary.nodes
        pings = summary.pings
        selectedHost = store.selectedHost
        syncedFromRemote = summary.syncedFromRemote
        if let f = summary.failover {
            failoverNotice = f
        } else {
            failoverNotice = store.latestFailoverNotice()
        }
        hasCompletedPing = true
        isRefreshing = false
    }
}

struct CDNSwitcherSheetView: View {
    @StateObject private var viewModel = CDNSwitcherViewModel()
    let onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            List {
                statusSection
                nodesSection
                customNodeSection
            }
            .navigationTitle("Выбор CDN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await viewModel.refreshAll() }
                    } label: {
                        if viewModel.isRefreshing {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(viewModel.isRefreshing)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") {
                        onDismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .task {
                await viewModel.refreshAll()
            }
        }
    }

    private var statusSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(dotColor(for: viewModel.activeNode.colorKey))
                        .frame(width: 11, height: 11)

                    VStack(alignment: .leading, spacing: 3) {
                        if viewModel.selectedHost == nil {
                            Text("Подмена выключена (Авто)")
                                .font(.subheadline.weight(.semibold))
                            Text("HDRezka использует стандартные серверы")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            let pingSuffix = viewModel.activePingText.map { " (\($0))" } ?? ""
                            Text("Активен: \(viewModel.activeNode.shortName)\(pingSuffix)")
                                .font(.subheadline.weight(.semibold))

                            if viewModel.stats.rewrittenCount > 0 {
                                let fromPart = viewModel.stats.lastOriginalHost.map { " • было \($0)" } ?? ""
                                Text("Подменено потоков: \(viewModel.stats.rewrittenCount)\(fromPart)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Запустите любой фильм — хосты подменятся автоматически")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if let notice = viewModel.failoverNotice {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .foregroundStyle(.orange)
                        Text(notice.displayMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var nodesSection: some View {
        Section {
            ForEach(viewModel.visibleNodes) { node in
                let isSelected = viewModel.selectedHost == node.host
                Button {
                    viewModel.select(node.host)
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(dotColor(for: node.colorKey))
                            .frame(width: 10, height: 10)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(node.name)
                                .font(.body.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(.primary)
                            Text(node.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if let host = node.host {
                            pingLabel(for: host)
                        }

                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 18)
                        } else {
                            Spacer().frame(width: 18)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Живые серверы CDN (по пингу)")
        } footer: {
            Text(nodesFooterText)
        }
    }

    private var nodesFooterText: String {
        if viewModel.isRefreshing && !viewModel.hasCompletedPing {
            return "Обновляем список узлов и замеряем пинг с iPhone..."
        }
        var parts: [String] = ["Живых узлов: \(viewModel.liveCount)"]
        if viewModel.hiddenOfflineCount > 0 {
            parts.append("скрыто офлайн: \(viewModel.hiddenOfflineCount)")
        }
        if viewModel.syncedFromRemote {
            parts.append("обновлено с GitHub")
        }
        return parts.joined(separator: " • ") + ". Если текущий узел упадёт, плагин сам переключится на самый быстрый."
    }

    private var customNodeSection: some View {
        Section("Свой CDN-узел") {
            HStack(spacing: 8) {
                TextField("Например: lilac.voidviral.org", text: $viewModel.customHostInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                Button("Выбрать") {
                    viewModel.addCustomHost()
                }
                .disabled(CDNRewriter.normalizeHost(viewModel.customHostInput) == nil)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private func pingLabel(for host: String) -> some View {
        if let res = viewModel.pings[host] {
            if res.isReachable, let ms = res.latencyMs {
                Text("\(ms) мс")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(pingColor(ms: ms))
            } else {
                Text("офлайн")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.red)
            }
        } else if viewModel.isRefreshing {
            ProgressView()
                .scaleEffect(0.75)
        } else {
            Text("—")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func pingColor(ms: Int) -> Color {
        if ms < 1300 { return .green }
        if ms < 2000 { return .orange }
        return .red
    }

    private func dotColor(for key: String) -> Color {
        switch key {
        case "green": return .green
        case "blue": return .blue
        case "red": return .red
        case "orange": return .orange
        case "purple": return .purple
        default: return .secondary
        }
    }
}
