import SwiftUI

struct AppearanceView: View {
    @AppStorage("appearance.mode") private var mode = AppAppearance.system.rawValue

    var body: some View {
        SettingsPage(title: "Appearance") {
            Section {
                ForEach(AppAppearance.allCases) { appearance in
                    Button {
                        mode = appearance.rawValue
                    } label: {
                        SettingsChoiceRow(
                            title: appearance.title,
                            detail: nil,
                            symbol: appearance.symbol,
                            selected: mode == appearance.rawValue
                        )
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Theme")
            } footer: {
                Text("System follows the appearance selected in iPhone Settings.")
            }
        }
    }
}

#Preview {
    NavigationStack {
        AppearanceView()
    }
}
