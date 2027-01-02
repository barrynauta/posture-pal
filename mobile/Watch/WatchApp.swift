import SwiftUI
import UserNotifications
import WatchKit

@main
struct PosturePalWatchApp: App {
    @StateObject private var model = WatchModel()

    var body: some Scene {
        WindowGroup { WatchView().environmentObject(model) }
        // the full-screen notification: the Pal does its moves on your wrist
        WKNotificationScene(controller: NudgeController.self, category: "posture")
    }
}

@MainActor
final class WatchModel: ObservableObject {
    @Published private(set) var settings: NudgeSettings

    init() {
        settings = UserDefaults.standard.data(forKey: "settings")
            .flatMap { try? JSONDecoder().decode(NudgeSettings.self, from: $0) } ?? NudgeSettings()
        PhoneWatchLink.shared.onSettings = { [weak self] in self?.keep($0) }
        PhoneWatchLink.shared.start()
    }

    /// Shows the change at once; the iPhone does the planning and sends its settings back.
    func pause(_ request: PauseRequest) {
        var changed = settings
        request.apply(to: &changed)
        keep(changed)
        PhoneWatchLink.shared.send(request)
        WKInterfaceDevice.current().play(.click)
    }

    private func keep(_ new: NudgeSettings) {
        settings = new
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: "settings")
    }
}

struct WatchView: View {
    @EnvironmentObject private var model: WatchModel
    @State private var start: Date?
    @State private var line = NudgePlan.lines[0]
    @State private var turn = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                PalStage(character: Pal.resolve(model.settings.character, turn: turn), line: line, start: start)
                    .frame(height: 140)
                    .onTapGesture(perform: visit)
                    .accessibilityAddTraits(.isButton)
                TimelineView(.everyMinute) { time in
                    Text(NudgeText.status(model.settings, now: time.date))
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                if model.settings.enabled {
                    if model.settings.isPaused() {
                        Button("Resume") { model.pause(.resume) }
                    } else {
                        Button("Pause 1 hour") { model.pause(.hour) }
                        Button("Until tomorrow") { model.pause(.tomorrow) }
                    }
                }
            }
        }
        .onAppear(perform: visit)
    }

    private func visit() {
        turn += 1
        line = NudgePlan.lines.randomElement()!
        start = Date()
        WKInterfaceDevice.current().play(.start)
    }
}

final class NudgeController: WKUserNotificationHostingController<NudgeView> {
    private var character = Pal.names[0]
    private var line = NudgePlan.lines[0]
    private var start: Date?

    override var body: NudgeView { NudgeView(character: character, line: line, start: start) }

    override func didReceive(_ notification: UNNotification) {
        let info = notification.request.content.userInfo
        character = Pal.resolve(info["character"] as? String ?? "", turn: 0)
        line = info["line"] as? String ?? notification.request.content.title
        start = Date()
    }
}

struct NudgeView: View {
    let character: String
    let line: String
    let start: Date?

    var body: some View { PalStage(character: character, line: line, start: start).frame(height: 150) }
}
