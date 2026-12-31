import Foundation
import WatchConnectivity

/// Carries the settings from the iPhone to the watch, and pause requests back.
final class PhoneWatchLink: NSObject, WCSessionDelegate {
    static let shared = PhoneWatchLink()

    /// On the watch: new settings. On the iPhone: a pause request. Both on the main actor.
    @MainActor var onSettings: ((NudgeSettings) -> Void)?
    @MainActor var onPause: ((PauseRequest) -> Void)?
    /// On the iPhone: the watch is ready, send it the settings.
    @MainActor var onReady: (() -> Void)?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ settings: NudgeSettings) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              let data = try? JSONEncoder().encode(settings) else { return }
        try? WCSession.default.updateApplicationContext(["settings": data])
    }

    func send(_ request: PauseRequest) {
        let session = WCSession.default
        let message = ["pause": request.rawValue]
        if session.isReachable {
            session.sendMessage(message, replyHandler: nil) { _ in session.transferUserInfo(message) }
        } else {
            session.transferUserInfo(message)
        }
    }

    private func receive(_ message: [String: Any]) {
        if let raw = message["pause"] as? String, let request = PauseRequest(rawValue: raw) {
            Task { @MainActor in self.onPause?(request) }
        }
        if let data = message["settings"] as? Data, let settings = try? JSONDecoder().decode(NudgeSettings.self, from: data) {
            Task { @MainActor in self.onSettings?(settings) }
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        receive(session.receivedApplicationContext)
        Task { @MainActor in self.onReady?() }
    }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { receive(message) }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) { receive(userInfo) }
    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) { receive(context) }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif
}
