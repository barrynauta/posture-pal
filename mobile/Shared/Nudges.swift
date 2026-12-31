import Foundation

/// What you choose on the iPhone. The watch gets a copy.
struct NudgeSettings: Codable, Equatable {
    var enabled = true
    /// 1 is Sunday, 2 is Monday, as in Calendar.
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    var startMinute = 9 * 60
    var endMinute = 17 * 60 + 30
    var interval = 45
    /// A character's name, or "random".
    var character = "bear"
    var pausedUntil: Date?

    func isPaused(at now: Date = Date()) -> Bool { pausedUntil.map { $0 > now } ?? false }
}

struct Nudge: Equatable {
    var date: Date
    var line: String
    var character: String
}

/// Works out when the Pal comes. No iOS calls, so it is easy to test.
enum NudgePlan {
    static let lines = [
        "Sit tall",
        "Shoulders back, chest open",
        "Long neck, chin in",
        "Feet flat, sit tall",
        "Breathe in, grow tall",
    ]

    /// The next `count` nudges. The first of a day comes one interval after the start of the day.
    static func next(_ count: Int, after now: Date, settings: NudgeSettings, calendar: Calendar = .current) -> [Nudge] {
        guard settings.enabled, !settings.weekdays.isEmpty, settings.interval > 0,
              settings.startMinute + settings.interval <= settings.endMinute else { return [] }
        let from = max(now, settings.pausedUntil ?? now)
        var out: [Nudge] = []
        var day = calendar.startOfDay(for: from)
        while out.count < count {
            if settings.weekdays.contains(calendar.component(.weekday, from: day)) {
                for minute in stride(from: settings.startMinute + settings.interval, through: settings.endMinute, by: settings.interval) {
                    // by clock time, so it stays right when the clocks change
                    guard let date = calendar.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: day),
                          date > from, out.count < count else { continue }
                    let turn = Int(date.timeIntervalSinceReferenceDate / 60)
                    out.append(Nudge(date: date, line: lines[turn / 5 % lines.count],
                                     character: Pal.resolve(settings.character, turn: turn / 5)))
                }
            }
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = tomorrow
        }
        return out
    }
}

/// What the watch and the notification buttons can ask for.
enum PauseRequest: String {
    case hour, tomorrow, resume

    func apply(to settings: inout NudgeSettings, now: Date = Date(), calendar: Calendar = .current) {
        switch self {
        case .hour: settings.pausedUntil = now.addingTimeInterval(3600)
        case .tomorrow: settings.pausedUntil = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        case .resume: settings.pausedUntil = nil
        }
    }
}

enum NudgeText {
    static func status(_ settings: NudgeSettings, now: Date = Date()) -> String {
        guard settings.enabled else { return "Nudges are off" }
        guard let next = NudgePlan.next(1, after: now, settings: settings).first else { return "No nudges with these times" }
        let day = Calendar.current.isDate(next.date, inSameDayAs: now)
        let when = day ? next.date.formatted(date: .omitted, time: .shortened)
                       : next.date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        return (settings.isPaused(at: now) ? "Paused, back at " : "Next nudge at ") + when
    }
}
