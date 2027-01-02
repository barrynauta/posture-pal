import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: NudgeStore
    @EnvironmentObject private var visit: Visit
    @Environment(\.openURL) private var openURL

    private var character: String {
        visit.character ?? Pal.resolve(store.settings.character, turn: Int((visit.start ?? .distantPast).timeIntervalSince1970))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        PalStage(character: character, line: visit.line, start: visit.start)
                            .frame(height: 260)
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture { visit.play() }
                            .accessibilityAddTraits(.isButton)
                        TimelineView(.everyMinute) { time in
                            Text(NudgeText.status(store.settings, now: time.date)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                }
                permission
                pause
                when
                Section {
                    Picker("Character", selection: $store.settings.character) {
                        ForEach(Pal.names + [Pal.random], id: \.self) { Text(Pal.title($0)).tag($0) }
                    }
                } footer: {
                    Text("Tap the Pal for a visit now. When your iPhone is locked, nudges go to your Apple Watch.")
                }
            }
            .navigationTitle("Posture Pal")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: store.settings.character) { visit.play() }
        }
    }

    @ViewBuilder private var permission: some View {
        if store.allowed == false {
            Section {
                Button("Allow notifications in Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            } footer: { Text("Without notifications the Pal cannot come by.") }
        } else if store.allowed == nil {
            Section { Button("Allow notifications") { Task { await store.askPermission() } } }
                footer: { Text("The Pal comes by as a notification, also on your watch.") }
        }
    }

    @ViewBuilder private var pause: some View {
        Section {
            Toggle("Nudges", isOn: $store.settings.enabled)
            if store.settings.enabled {
                if store.settings.isPaused() {
                    Button("Resume now") { store.pause(.resume) }
                } else {
                    Button("Pause 1 hour") { store.pause(.hour) }
                    Button("Pause until tomorrow") { store.pause(.tomorrow) }
                }
            }
        }
    }

    private var when: some View {
        Section("When") {
            HStack {
                ForEach(orderedDays, id: \.self) { day in
                    let on = store.settings.weekdays.contains(day)
                    Button(Calendar.current.veryShortStandaloneWeekdaySymbols[day - 1]) {
                        if on { store.settings.weekdays.remove(day) } else { store.settings.weekdays.insert(day) }
                    }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
                    .accessibilityLabel(Calendar.current.standaloneWeekdaySymbols[day - 1])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            DatePicker("From", selection: time(\.startMinute), displayedComponents: .hourAndMinute)
            DatePicker("Until", selection: time(\.endMinute), displayedComponents: .hourAndMinute)
            Picker("Every", selection: $store.settings.interval) {
                ForEach([20, 30, 45, 60, 90], id: \.self) { Text("\($0) minutes").tag($0) }
            }
        }
    }

    private var orderedDays: [Int] { (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 } }

    private func time(_ path: WritableKeyPath<NudgeSettings, Int>) -> Binding<Date> {
        Binding {
            let m = store.settings[keyPath: path]
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        } set: {
            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
            store.settings[keyPath: path] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
    }
}
