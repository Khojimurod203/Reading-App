import SwiftUI
import UserNotifications

struct WeeklySummaryView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("notifications.weekly.enabled") private var isEnabled = false
    @AppStorage("notifications.weekly.weekday") private var weekday = 1
    @AppStorage("notifications.weekly.hour") private var hour = 18
    @AppStorage("notifications.weekly.minute") private var minute = 0

    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var errorMessage: String?

    private let weekdays: [(value: Int, title: LocalizedStringResource)] = [
        (1, "Sunday"), (2, "Monday"), (3, "Tuesday"), (4, "Wednesday"),
        (5, "Thursday"), (6, "Friday"), (7, "Saturday")
    ]

    private var summaryTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? .now
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                hour = components.hour ?? 18
                minute = components.minute ?? 0
                if isEnabled {
                    Task { await updateSchedule() }
                }
            }
        )
    }

    var body: some View {
        SettingsPage(title: "Weekly Summary") {
            Section {
                Toggle("Weekly reading summary", isOn: $isEnabled)
                    .onChange(of: isEnabled) {
                        Task { await updateSchedule() }
                    }

                Picker("Day", selection: $weekday) {
                    ForEach(weekdays, id: \.value) { item in
                        Text(item.title).tag(item.value)
                    }
                }
                .disabled(!isEnabled)
                .onChange(of: weekday) {
                    if isEnabled {
                        Task { await updateSchedule() }
                    }
                }

                DatePicker("Time", selection: summaryTime, displayedComponents: .hourAndMinute)
                    .disabled(!isEnabled)
            } footer: {
                Text("Receive a weekly reminder to review your reading activity.")
            }

            if status == .denied {
                Section {
                    Button("Open Notification Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
        }
        .task {
            status = await NotificationSettingsService.authorizationStatus()
        }
    }

    private func updateSchedule() async {
        errorMessage = nil

        guard isEnabled else {
            NotificationSettingsService.cancelWeekly()
            return
        }

        do {
            if status == .notDetermined {
                _ = try await NotificationSettingsService.requestAuthorization()
                status = await NotificationSettingsService.authorizationStatus()
            }
            guard status == .authorized || status == .provisional || status == .ephemeral else {
                isEnabled = false
                return
            }
            try await NotificationSettingsService.scheduleWeekly(
                weekday: weekday,
                hour: hour,
                minute: minute
            )
        } catch {
            isEnabled = false
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack {
        WeeklySummaryView()
    }
}
