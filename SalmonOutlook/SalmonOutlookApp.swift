import SwiftUI
import UserNotifications

@main
struct SalmonOutlookApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = OutlookStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .onAppear {
                    delegate.store = store
                    if let id = delegate.pending { store.notificationScreenID = id; delegate.pending = nil }
                }
        }
        .onChange(of: phase) { _, p in
            // Back in front: look for new alerts; going to the background: ask iOS to wake us later
            if p == .active { Task { await AlertCenter.shared.check() } }
            if p == .background { AlertCenter.scheduleBackground() }
        }
        // iOS wakes the app now and then: check the alerts, then book the next wake-up
        .backgroundTask(.appRefresh(AlertCenter.taskID)) {
            await AlertCenter.scheduleBackground()
            await AlertCenter.shared.check()
        }
    }
}

/// Receives the tap on a notification and opens the page it points to (userInfo["screen"]).
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var store: OutlookStore?
    var pending: String?     // tap received before the screen was ready

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        AlertCenter.registerCategories()
        return true
    }

    // Show the banner even when the app is open
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        // "Read the article" under an expanded alert
        if response.actionIdentifier == "read", let s = info["url"] as? String, let u = URL(string: s) {
            await MainActor.run { UIApplication.shared.open(u) }
            return
        }
        guard let id = info["screen"] as? String else { return }
        await MainActor.run {
            if let store = self.store { store.notificationScreenID = id } else { self.pending = id }
        }
    }
}

/// Local notifications, used to try the experience before Apple push notifications are set up.
enum Notifier {
    /// Sends, in a few seconds, the notification of a page (title and text come from its JSON).
    enum Outcome { case scheduled, denied }

    @MainActor
    static func simulate(_ screen: Screen, store: OutlookStore, delay: TimeInterval = 5) async -> Outcome {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .denied: return .denied
        case .notDetermined:
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            if !granted { return .denied }
        default: break
        }
        await store.refresh(screen)
        let text = store.outlook(screen.id)?.notification
        let content = UNMutableNotificationContent()
        content.title = text?.title ?? screen.title
        content.body = text?.body ?? "New data. Tap to read."
        content.sound = .default
        content.userInfo = ["screen": screen.id]
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))
        do { try await center.add(request) } catch { return .denied }
        return .scheduled
    }
}
