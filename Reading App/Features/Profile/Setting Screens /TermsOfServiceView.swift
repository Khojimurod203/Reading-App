import SwiftUI

struct TermsOfServiceView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                TermsHeader()

                TermsSection(
                    title: "Using Reading App",
                    text: "You may use Reading App to organize and read documents and public-domain ebooks that you are legally permitted to access. You are responsible for the files you import and for complying with applicable copyright laws."
                )

                TermsSection(
                    title: "Accounts",
                    text: "You are responsible for maintaining the security of your account credentials and for activity performed through your account. Provide accurate information and notify support if you believe your account has been compromised."
                )

                TermsSection(
                    title: "Third-party services",
                    text: "Authentication, synchronization, and public book downloads depend on third-party services. Their availability and terms may change, and Reading App cannot guarantee uninterrupted access to those services."
                )

                TermsSection(
                    title: "Acceptable use",
                    text: "Do not misuse the service, attempt unauthorized access, interfere with other users, distribute malicious content, or use the app in violation of applicable law."
                )

                TermsSection(
                    title: "Availability and changes",
                    text: "Features may be updated, suspended, or discontinued. The app is provided without a guarantee that it will always be error-free or available."
                )

                TermsSection(
                    title: "Limitation",
                    text: "To the extent permitted by law, the app’s developer is not responsible for indirect losses, lost data, or issues caused by third-party services or files supplied by users."
                )

            }
            .padding()
        }
        .navigationTitle("Terms of Service")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct TermsHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Terms of Service")
                .font(.largeTitle.bold())
            Text("Last updated: November 11, 2026")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("By using Reading App, you agree to these terms.")
        }
    }
}

private struct TermsSection: View {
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
        TermsOfServiceView()
    }
}
