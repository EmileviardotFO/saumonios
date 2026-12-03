import Foundation
import Observation

/// One screen of the app, as listed in data/app/manifest.json.
struct Screen: Identifiable, Hashable, Sendable, Decodable {
    let id: String          // "global", "no", "gb_mortality"...
    let title: String
    let file: String        // path under data/, e.g. "outlook_no.json" or "app/gb_mortality.json"
    var icon: String? = nil
    var intro: String? = nil   // plain-language explanation shown at the top of the screen
}

/// One category of the side menu (News, Norway, Chile... Markets), with up to five sections for the bottom bar.
struct AppTab: Identifiable, Hashable, Sendable, Decodable {
    let id: String
    let title: String
    let icon: String
    var flag: String? = nil          // emoji flag shown in the menu and the header
    var colors: [String]? = nil      // two hex colours for the header gradient
    let screens: [Screen]
}

/// The tabs and their screens. Comes from the data repository, so a new screen appears without an app update.
struct Manifest: Decodable, Sendable {
    let tabs: [AppTab]
    var alerts: [Screen] = []      // pages opened from a notification
    enum CodingKeys: String, CodingKey { case tabs = "categories", alerts }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tabs = try c.decode([AppTab].self, forKey: .tabs)
        alerts = (try? c.decodeIfPresent([Screen].self, forKey: .alerts)) ?? []
    }

    /// Used before the first download, and offline if nothing was ever saved.
    static let fallback = Manifest(tabs: [
        AppTab(id: "news", title: "News", icon: "newspaper.fill", flag: "📰",
               screens: [Screen(id: "global", title: "Supply 2027", file: "outlook_global.json", icon: "globe.europe.africa.fill")]),
        AppTab(id: "norway", title: "Norway", icon: "n.circle.fill", flag: "🇳🇴", colors: ["#BA0C2F", "#00205B"],
               screens: [Screen(id: "no", title: "Outlook", file: "outlook_no.json", icon: "chart.bar.fill")]),
        AppTab(id: "chile", title: "Chile", icon: "c.circle.fill", flag: "🇨🇱", colors: ["#D52B1E", "#0039A6"],
               screens: [Screen(id: "cl", title: "Outlook", file: "outlook_cl.json", icon: "chart.bar.fill")]),
        AppTab(id: "scotland", title: "Scotland", icon: "s.circle.fill", flag: "🏴󠁧󠁢󠁳󠁣󠁴󠁿", colors: ["#1a6fc4", "#002f6c"],
               screens: [Screen(id: "gb", title: "Outlook", file: "outlook_gb.json", icon: "chart.bar.fill")]),
        AppTab(id: "faroe", title: "Faroe Islands", icon: "f.circle.fill", flag: "🇫🇴", colors: ["#1a73c9", "#c8102e"],
               screens: [Screen(id: "fo", title: "Outlook", file: "outlook_fo.json", icon: "chart.bar.fill")]),
        AppTab(id: "canada", title: "Canada", icon: "leaf.fill", flag: "🇨🇦", colors: ["#e0242b", "#8a0f14"],
               screens: [Screen(id: "ca", title: "Outlook", file: "outlook_ca.json", icon: "chart.bar.fill")]),
    ])

    init(tabs: [AppTab]) { self.tabs = tabs }

    var all: [Screen] { tabs.flatMap(\.screens) + alerts }

    /// Maps a link of the website to a screen of the app, when the app has one.
    func screen(forHref href: String) -> Screen? {
        if let b = URLComponents(string: href)?.queryItems?.first(where: { $0.name == "b" })?.value {
            return all.first { $0.id == b }
        }
        let page = href.split(separator: "#").first.map(String.init) ?? href
        let pages = ["scotland-outlook.html": "gb", "scotland-mortality.html": "gb_mortality",
                     "scotland-cycles.html": "gb_stocking"]
        if let id = pages[page] { return all.first { $0.id == id } }
        return nil
    }
}

enum Source {
    /// Public JSON, read only. No key, no backend.
    static let data = URL(string: "https://raw.githubusercontent.com/EmileviardotFO/saumon/main/data/")!
    /// Website, for deep links to the full pages.
    static let site = URL(string: "https://emileviardotfo.github.io/saumon/docs/")!

    static func page(_ href: String) -> URL? { URL(string: href, relativeTo: site)?.absoluteURL }
}

@MainActor
@Observable
final class OutlookStore {
    private(set) var manifest: Manifest = .fallback
    private(set) var outlooks: [String: Outlook] = [:]
    private(set) var failed: Set<String> = []
    /// Screen to open because the user tapped a notification.
    var notificationScreenID: String? = nil

    private let cacheDir: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("outlook", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() {
        // Show the last saved data at once, even offline.
        if let data = cached("app/manifest.json"), let m = try? JSONDecoder().decode(Manifest.self, from: data) {
            manifest = m
        }
        for s in manifest.all {
            if let data = cached(s.file), let o = try? JSONDecoder().decode(Outlook.self, from: data) {
                outlooks[s.id] = o
            }
        }
    }

    func outlook(_ id: String) -> Outlook? { outlooks[id] }

    func refreshManifest() async {
        if let data = await download("app/manifest.json"),
           let m = try? JSONDecoder().decode(Manifest.self, from: data) {
            manifest = m
            save(data, "app/manifest.json")
        }
    }

    /// Downloads one screen. If the network fails, the cached version stays on screen.
    func refresh(_ screen: Screen) async {
        if let data = await download(screen.file), let o = try? JSONDecoder().decode(Outlook.self, from: data) {
            outlooks[screen.id] = o
            failed.remove(screen.id)
            save(data, screen.file)
        } else {
            failed.insert(screen.id)
        }
    }

    func refreshAll() async {
        await refreshManifest()
        let screens = manifest.all
        await withTaskGroup(of: Void.self) { group in
            for s in screens { group.addTask { await self.refresh(s) } }
        }
    }

    // MARK: - Network and cache

    private func download(_ file: String) async -> Data? {
        // A new value each minute: the GitHub CDN serves a fresh copy instead of one cached for 5 minutes
        var comps = URLComponents(url: Source.data.appendingPathComponent(file), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "v", value: String(Int(Date().timeIntervalSince1970 / 60)))]
        var request = URLRequest(url: comps.url ?? Source.data.appendingPathComponent(file))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        guard let result = try? await URLSession.shared.data(for: request),
              (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return result.0
    }

    private func cacheURL(_ file: String) -> URL {
        cacheDir.appendingPathComponent(file.replacingOccurrences(of: "/", with: "__"))
    }

    private func cached(_ file: String) -> Data? { try? Data(contentsOf: cacheURL(file)) }

    private func save(_ data: Data, _ file: String) { try? data.write(to: cacheURL(file), options: .atomic) }
}
