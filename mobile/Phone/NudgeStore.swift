import Foundation
import UserNotifications

/// Keeps the settings, and keeps iOS supplied with the next nudges.
@MainActor
final class NudgeStore: ObservableObject {
    static let shared = NudgeStore()
    static let category = "posture"

    @Published var settings: NudgeSettings {
        didSet { if settings != oldValue { save(); refill() } }
    }
    @Published private(set) var allowed: Bool?      // nil: not asked yet

    private let defaults = UserDefaults.standard
    private var work: Task<Void, Never>?
    /// iOS keeps at most 64 waiting notifications per app.
    private let ahead = 60

    private init() {
        settings = defaults.data(forKey: "settings").flatMap { try? JSONDecoder().decode(NudgeSettings.self, from: $0) } ?? NudgeSettings()
    }

    func start() {
        let pause = UNNotificationAction(identifier: PauseRequest.hour.rawValue, title: "Pause 1 hour")
        let tomorrow = UNNotificationAction(identifier: PauseRequest.tomorrow.rawValue, title: "Pause until tomorrow")
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [pause, tomorrow], intentIdentifiers: [])
        ])
        let link = PhoneWatchLink.shared
        link.onPause = { [weak self] in self?.pause($0) }
        link.onReady = { [weak self] in if let self { link.send(self.settings) } }
        link.start()
    }

    func pause(_ request: PauseRequest) {
        var changed = settings
        request.apply(to: &changed)
        settings = changed
    }

    func askPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        await checkPermission()
        refill()
    }

    func checkPermission() async {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: allowed = nil
        case .denied: allowed = false
        default: allowed = true
        }
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(settings), forKey: "settings")
        PhoneWatchLink.shared.send(settings)
    }

    /// Replaces the waiting nudges with the next ones, shortly after the last change.
    func refill() {
        work?.cancel()
        work = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await refillNow()
        }
    }

    func refillNow() async {
        let center = UNUserNotificationCenter.current()
        let nudges = NudgePlan.next(ahead, after: Date(), settings: settings)
        center.removeAllPendingNotificationRequests()
        for (i, nudge) in nudges.enumerated() {
            if Task.isCancelled { return }
            let content = UNMutableNotificationContent()
            content.title = nudge.line
            // the last one says why it goes quiet after it
            if i == nudges.count - 1, nudges.count == ahead { content.body = "Open Posture Pal to keep the nudges coming" }
            content.sound = .default
            content.categoryIdentifier = Self.category
            content.threadIdentifier = Self.category
            content.userInfo = ["character": nudge.character, "line": nudge.line]
            if let picture = Self.attachment(nudge.character, i) { content.attachments = [picture] }
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: nudge.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: "nudge-\(i)", content: content, trigger: trigger))
        }
    }

    /// iOS moves an attached file away, so every notification gets its own copy.
    private static func attachment(_ character: String, _ i: Int) -> UNNotificationAttachment? {
        guard let source = Pal.heroURL(character) else { return nil }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("nudge-\(i)-\(UUID().uuidString).png")
        guard (try? FileManager.default.copyItem(at: source, to: copy)) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: "pal", url: copy)
    }
}
