import SwiftUI
import UserNotifications

struct DailyReminderView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("notifications.daily.enabled") private var isEnabled = false
    @AppStorage("notifications.daily.hour") private var hour = 20
    @AppStorage("notifications.daily.minute") private var minute = 0

    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var errorMessage: String?

    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? .now
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                hour = components.hour ?? 20
                minute = components.minute ?? 0
                if isEnabled {
                    Task { await updateSchedule() }
                }
            }
        )
    }

    var body: some View {
        SettingsPage(title: "Daily Reminder") {
            Section {
                Toggle("Daily reading reminder", isOn: $isEnabled)
                    .onChange(of: isEnabled) {
                        Task { await updateSchedule() }
                    }

                DatePicker("Reminder time", selection: reminderTime, displayedComponents: .hourAndMinute)
                    .disabled(!isEnabled)
            } footer: {
                Text("The reminder is scheduled on this device and can be changed at any time.")
            }

            if status == .denied {
                Section {
                    Button("Open Notification Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            openURL(url)
                        }
                    }
                } footer: {
                    Text("Notifications are disabled for this app in iPhone Settings.")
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
            NotificationSettingsService.cancelDaily()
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
            try await NotificationSettingsService.scheduleDaily(hour: hour, minute: minute)
        } catch {
            isEnabled = false
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack {
        DailyReminderView()
    }
}
