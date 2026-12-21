import AppKit
import SwiftUI

enum UpdateState: Equatable {
    case idle
    case checking
    case current
    case available(String, URL)
    case failed
}

@MainActor
final class UpdateCenter: ObservableObject {
    static let shared = UpdateCenter()

    @Published private(set) var state: UpdateState = .idle

    func check(reportFailure: Bool) {
        guard state != .checking else { return }
        let previous = state
        state = .checking
        Task {
            let next = await UpdateLookup.fetch()
            if case .failed = next, !reportFailure {
                state = previous == .checking ? .idle : previous
                return
            }
            state = next
        }
    }

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}

private enum UpdateLookup {
    static let feed = URL(string: "https://uecstudio.com/skillhub/version.json")!

    static func fetch() async -> UpdateState {
        var request = URLRequest(url: feed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("SkillHub", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return .failed }
            let note = try JSONDecoder().decode(ReleaseNote.self, from: data)
            guard let url = URL(string: note.url) else { return .failed }
            let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            if Self.isNewer(note.version, than: current) {
                return .available(note.version, url)
            }
            return .current
        } catch {
            return .failed
        }
    }

    static func isNewer(_ latest: String, than current: String) -> Bool {
        let next = parts(latest)
        let now = parts(current)
        let count = max(next.count, now.count)
        for index in 0..<count {
            let left = index < next.count ? next[index] : 0
            let right = index < now.count ? now[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    private static func parts(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 }
    }
}

struct UpdateControls: View {
    var chinese: Bool
    @ObservedObject private var updates = UpdateCenter.shared

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button(updates.state == .checking ? s("正在检查…", "Checking…") : s("检查更新", "Check for Updates")) {
                    updates.check(reportFailure: true)
                }
                .disabled(updates.state == .checking)

                if case .available(let version, let url) = updates.state {
                    Button(s("下载 \(version)", "Download \(version)")) {
                        updates.open(url)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            if let note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private var note: String? {
        switch updates.state {
        case .current:
            s("已是最新版本。", "This is the latest version.")
        case .available(let version, _):
            s("有新版本 \(version)。", "Version \(version) is available.")
        case .failed:
            s("没能连上。", "Couldn't connect.")
        case .idle, .checking:
            nil
        }
    }

    private func s(_ zh: String, _ en: String) -> String {
        chinese ? zh : en
    }
}

private struct ReleaseNote: Decodable {
    var version: String
    var url: String
}
