import SwiftUI

struct DailyGoalView: View {
    @AppStorage("reading.dailyGoalMinutes") private var dailyGoalMinutes = 30

    var body: some View {
        SettingsPage(title: "Daily Goal") {
            Section {
                Stepper(value: $dailyGoalMinutes, in: 5...180, step: 5) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(dailyGoalMinutes) minutes")
                            .font(.headline)
                        Text("Every day")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Reading target")
            } footer: {
                Text("Your goal is used to calculate streaks and weekly progress.")
            }

            Section("Quick choices") {
                HStack {
                    ForEach([15, 30, 45, 60], id: \.self) { minutes in
                        Button("\(minutes)m") {
                            dailyGoalMinutes = minutes
                        }
                        .buttonStyle(.bordered)
                        .tint(dailyGoalMinutes == minutes ? .accentColor : .secondary)
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        DailyGoalView()
    }
}
