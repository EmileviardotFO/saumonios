import Foundation
import Observation
import UserNotifications
import BackgroundTasks

/// One alert of data/alerts.json, written by the data repo (scripts/build_alerts.py).
struct AlertItem: Codable, Identifiable, Hashable {
    let id: String
    let cat: String
    let title: String
    var body: String? = nil
    var basin: String? = nil
    var url: String? = nil
    var screen: String? = nil
    var source: String? = nil
    var flash: Bool? = nil
    let date: String

    var when: Date? { AlertItem.parse(date) }

    /// "2026-12-03T18:18:05Z"
    static func parse(_ s: String) -> Date? { ISO8601DateFormatter().date(from: s) }
}

struct AlertFeed: Codable {
    struct Meta: Codable { var generated: String? = nil }
    var meta: Meta? = nil
    var alerts: [AlertItem]
}

/// The kinds of notification the user can switch on or off in Settings.
enum AlertKind: String, CaseIterable, Identifiable {
    case supply, prices, data, brief
    var id: String { rawValue }

    var title: String {
        switch self {
        case .supply: "Supply alerts"
        case .prices: "Prices"
        case .data: "Data updates"
        case .brief: "Weekly brief"
        }
    }

    var detail: String {
        switch self {
        case .supply: "Fish deaths with a size, harvest or guidance cuts, big biological events. Headlines sorted by Claude."
        case .prices: "Each Wednesday, the Norwegian export price of the week (SSB). Flagged as a flash at ±5 % or more."
        case .data: "A new month or week of data: Scotland mortality, Norway fish health, customs, world trade."
        case .brief: "Monday morning, when the weekly analysis of each basin is ready."
        }
    }

    var icon: String {
        switch self {
        case .supply: "exclamationmark.triangle.fill"
        case .prices: "chart.line.uptrend.xyaxis"
        case .data: "tray.and.arrow.down.fill"
        case .brief: "text.alignleft"
        }
    }

    var key: String { "notif.\(rawValue)" }
}

/// Reads data/alerts.json and shows, as iOS notifications, the new alerts of the kinds switched on.
/// Runs when the app comes to the front and in the background (iOS decides when, a few times a day).
/// Later, an Apple silent push will simply wake the app and call the same check.
@MainActor
@Observable
final class AlertCenter {
    static let shared = AlertCenter()
    static let taskID = "fo.viardot.SalmonOutlook.alerts"

    private(set) var alerts: [AlertItem] = []
    private(set) var lastCheck: Date? = UserDefaults.standard.object(forKey: "alerts.lastCheck") as? Date
    private(set) var authorization: UNAuthorizationStatus = .notDetermined

    private let defaults = UserDefaults.standard

    init() {
        for k in AlertKind.allCases where defaults.object(forKey: k.key) == nil { defaults.set(true, forKey: k.key) }
        if let data = try? Data(contentsOf: cacheURL), let feed = try? JSONDecoder().decode(AlertFeed.self, from: data) {
            alerts = feed.alerts
        }
    }

    func isOn(_ k: AlertKind) -> Bool { defaults.bool(forKey: k.key) }

    func latest(_ k: AlertKind) -> AlertItem? { alerts.first { $0.cat == k.rawValue } }

    // MARK: - Permission

    func refreshAuthorization() async {
        authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestPermission() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshAuthorization()
        return granted
    }

    // MARK: - Check

    /// Downloads the alerts and posts the new ones. Returns how many notifications were posted.
    @discardableResult
    func check() async -> Int {
        guard let data = await download(), let feed = try? JSONDecoder().decode(AlertFeed.self, from: data) else { return 0 }
        try? data.write(to: cacheURL, options: .atomic)
        alerts = feed.alerts
        lastCheck = Date()
        defaults.set(lastCheck, forKey: "alerts.lastCheck")

        var seen = Set(defaults.stringArray(forKey: "alerts.seen") ?? [])
        // First reading: everything already published counts as seen, so no burst of old alerts.
        let first = !defaults.bool(forKey: "alerts.started")
        defaults.set(true, forKey: "alerts.started")
        let fresh = feed.alerts.filter { a in
            !seen.contains(a.id) && (a.when.map { Date().timeIntervalSince($0) < 2 * 86_400 } ?? false)
                && (AlertKind(rawValue: a.cat).map(isOn) ?? false)
        }
        seen.formUnion(feed.alerts.map(\.id))
        defaults.set(Array(seen.suffix(500)), forKey: "alerts.seen")
        if first { return 0 }

        await refreshAuthorization()
        guard authorization == .authorized || authorization == .provisional else { return 0 }
        var posted = 0
        for a in fresh.prefix(4) {
            if (try? await UNUserNotificationCenter.current().add(request(a, delay: nil))) != nil { posted += 1 }
        }
        return posted
    }

    /// Sends, in a few seconds, the latest alert of a kind (or an example), to see what it looks like.
    func test(_ k: AlertKind) async -> Bool {
        await refreshAuthorization()
        if authorization == .notDetermined { _ = await requestPermission() }
        guard authorization == .authorized || authorization == .provisional else { return false }
        let a = latest(k) ?? AlertItem(id: "example-\(k.rawValue)", cat: k.rawValue, title: "\(k.title) · example",
                                       body: k.detail, date: "")
        return (try? await UNUserNotificationCenter.current().add(request(a, delay: 3))) != nil
    }

    private func request(_ a: AlertItem, delay: TimeInterval?) -> UNNotificationRequest {
        let c = UNMutableNotificationContent()
        c.title = a.title
        c.body = a.body ?? ""
        c.sound = .default
        c.threadIdentifier = a.cat
        c.categoryIdentifier = a.url != nil ? "alert.article" : "alert"
        var info: [String: String] = ["alert": a.id]
        if let s = a.screen { info["screen"] = s }
        if let u = a.url { info["url"] = u }
        c.userInfo = info
        let trigger = delay.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }
        return UNNotificationRequest(identifier: delay == nil ? a.id : UUID().uuidString, content: c, trigger: trigger)
    }

    /// The buttons under an expanded notification.
    static func registerCategories() {
        let open = UNNotificationAction(identifier: "open", title: "Open in the app", options: [.foreground])
        let read = UNNotificationAction(identifier: "read", title: "Read the article", options: [.foreground])
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: "alert.article", actions: [open, read], intentIdentifiers: []),
            UNNotificationCategory(identifier: "alert", actions: [open], intentIdentifiers: []),
        ])
    }

    // MARK: - Background

    /// Asks iOS to wake the app again in about an hour (iOS decides the real time).
    static func scheduleBackground() {
        let r = BGAppRefreshTaskRequest(identifier: taskID)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    // MARK: - Network

    private var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("alerts.json")
    }

    private func download() async -> Data? {
        var comps = URLComponents(url: Source.data.appendingPathComponent("alerts.json"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "v", value: String(Int(Date().timeIntervalSince1970 / 60)))]
        var req = URLRequest(url: comps.url!)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        guard let result = try? await URLSession.shared.data(for: req),
              (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return result.0
    }
}
