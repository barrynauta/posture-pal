import BackgroundTasks
import SwiftUI
import UserNotifications

@main
struct PosturePalApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = NudgeStore.shared
    @StateObject private var visit = Visit.shared
    @Environment(\.scenePhase) private var phase

    private static let refill = "io.github.barrynauta.posturepal.refill"

    var body: some Scene {
        WindowGroup { ContentView().environmentObject(store).environmentObject(visit) }
            .onChange(of: phase) { _, now in
                switch now {
                case .active: Task { await store.checkPermission(); store.refill() }
                case .background: Self.planRefill()
                default: break
                }
            }
            .backgroundTask(.appRefresh(Self.refill)) {
                Self.planRefill()
                await NudgeStore.shared.refillNow()
            }
    }

    /// Asks iOS to wake the app about once a day to top up the nudges. iOS decides if and when.
    private static func planRefill() {
        let request = BGAppRefreshTaskRequest(identifier: refill)
        request.earliestBeginDate = Date().addingTimeInterval(20 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }
}

/// The visit on screen now.
@MainActor
final class Visit: ObservableObject {
    static let shared = Visit()
    @Published private(set) var start: Date?
    @Published private(set) var line = NudgePlan.lines[0]
    @Published private(set) var character: String?      // set when a notification brought one

    func play(line: String? = nil, character: String? = nil) {
        self.line = line ?? NudgePlan.lines.randomElement()!
        self.character = character
        start = Date()
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        MainActor.assumeIsolated { NudgeStore.shared.start() }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let line = info["line"] as? String, character = info["character"] as? String
        let action = response.actionIdentifier
        await MainActor.run {
            if let request = PauseRequest(rawValue: action) { NudgeStore.shared.pause(request) }
            else if action == UNNotificationDefaultActionIdentifier { Visit.shared.play(line: line, character: character) }
        }
        // the app may be asleep again right after a button: finish the new plan first
        if PauseRequest(rawValue: action) != nil { await NudgeStore.shared.refillNow() }
    }

    /// With the app open the Pal steps in on screen instead of as a banner.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let info = notification.request.content.userInfo
        let line = info["line"] as? String, character = info["character"] as? String
        await MainActor.run { Visit.shared.play(line: line, character: character) }
        return [.sound]
    }
}
