import SwiftUI

struct AppVersionView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }

    var body: some View {
        SettingsPage(title: "App Version") {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "books.vertical.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Reading App")
                            .font(.title2.bold())
                        Text("A focused home for your books and documents.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
            }

            Section("Version information") {
                LabeledContent("Version", value: version)
                LabeledContent("Build", value: build)
            }

            Section {
                Text("Made for readers who want a calm place to read, annotate, and track their progress.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    NavigationStack {
        AppVersionView()
    }
}
