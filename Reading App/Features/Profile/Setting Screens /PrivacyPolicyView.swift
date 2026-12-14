import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                LegalIntro(
                    title: "Privacy Policy",
                    updated: "Last updated: November 11, 2026",
                    summary: "Reading App is designed to keep your reading experience private and understandable."
                )

                LegalSection(
                    title: "Information you provide",
                    text: "When you create an account, the app may store your name, email address, library metadata, reading progress, bookmarks, and notes. Documents you import are stored on your device and may be uploaded for synchronization when you are signed in."
                )

                LegalSection(
                    title: "Services we use",
                    text: "Firebase provides authentication, database, and file synchronization. Google and Apple may process information when you choose their sign-in services. Public book metadata and downloads are requested from external catalog providers."
                )

                LegalSection(
                    title: "How information is used",
                    text: "Your information is used to provide account access, synchronize your library, restore reading progress, and support app features. Reading App does not sell your personal information."
                )

                LegalSection(
                    title: "Your choices",
                    text: "You can browse and search the public catalog as a guest, sign out at any time, disable notifications in system settings, and delete your account and synchronized data from Settings."
                )

                LegalSection(
                    title: "Security and retention",
                    text: "Reasonable safeguards are used to protect synchronized data. Information is retained while your account is active or as needed to provide the service and meet legal obligations."
                )

            }
            .padding()
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LegalIntro: View {
    let title: LocalizedStringResource
    let updated: LocalizedStringResource
    let summary: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.largeTitle.bold())
            Text(updated)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(summary)
                .font(.body)
        }
    }
}

private struct LegalSection: View {
    let title: LocalizedStringResource
    let text: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(text)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        PrivacyPolicyView()
    }
}
